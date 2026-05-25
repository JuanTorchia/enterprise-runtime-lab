param(
  [string]$Pattern = "shared\report\raw\2026-05-22-*-large-realistic-operational-day-vu-*-run-*-metadata.json",
  [switch]$AsMarkdown,
  [switch]$IncludeWarmup
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$patternWasSupplied = $PSBoundParameters.ContainsKey("Pattern")
$fullPatternPath = if ([System.IO.Path]::IsPathRooted($Pattern)) {
  $Pattern
} else {
  Join-Path $root $Pattern
}

$patternDirectory = Split-Path -Parent $fullPatternPath
if (!(Test-Path -LiteralPath $patternDirectory -PathType Container)) {
  throw "Phase 3 raw directory does not exist: $patternDirectory"
}

$files = @(Get-ChildItem -Path $fullPatternPath | Sort-Object Name)
if ($files.Count -eq 0 -and $patternWasSupplied) {
  throw "No Phase 3 metadata files matched explicit pattern: $Pattern"
}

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
  param(
    $Metric,
    [string]$SourcePath
  )

  if ($null -ne $Metric -and $null -ne $Metric.PSObject.Properties["rate"]) {
    return Convert-RequiredNumber -Value $Metric.rate -FieldPath "metrics.http_req_failed.rate" -SourcePath $SourcePath
  }
  if ($null -ne $Metric -and $null -ne $Metric.PSObject.Properties["value"]) {
    return Convert-RequiredNumber -Value $Metric.value -FieldPath "metrics.http_req_failed.value" -SourcePath $SourcePath
  }

  throw "Missing required numeric field 'metrics.http_req_failed.rate' or 'metrics.http_req_failed.value' in '$SourcePath'."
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

function Convert-RequiredNumber {
  param(
    $Value,
    [string]$FieldPath,
    [string]$SourcePath
  )

  if ($null -eq $Value) {
    throw "Missing required numeric field '$FieldPath' in '$SourcePath'."
  }
  if ($Value -is [bool]) {
    throw "Invalid numeric field '$FieldPath' in '$SourcePath': '$Value'."
  }
  if ($Value -is [string]) {
    if ([string]::IsNullOrWhiteSpace($Value)) {
      throw "Missing required numeric field '$FieldPath' in '$SourcePath'."
    }

    $parsed = 0.0
    if (![double]::TryParse(
        $Value,
        [System.Globalization.NumberStyles]::Float,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [ref]$parsed
      )) {
      throw "Invalid numeric field '$FieldPath' in '$SourcePath': '$Value'."
    }

    return $parsed
  }

  try {
    return [Convert]::ToDouble($Value, [System.Globalization.CultureInfo]::InvariantCulture)
  } catch {
    throw "Invalid numeric field '$FieldPath' in '$SourcePath': '$Value'."
  }
}

function Get-RequiredNumber {
  param(
    $Object,
    [string]$FieldPath,
    [string]$SourcePath
  )

  $value = Get-RequiredValue -Object $Object -FieldPath $FieldPath -SourcePath $SourcePath
  return Convert-RequiredNumber -Value $value -FieldPath $FieldPath -SourcePath $SourcePath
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

function Format-InvariantNumber {
  param($Value)

  return ([int]$Value).ToString([System.Globalization.CultureInfo]::InvariantCulture)
}

function Format-InvariantTwoDecimals {
  param($Value)

  return ([double]$Value).ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture)
}

function Format-InvariantOneDecimal {
  param($Value)

  return ([double]$Value).ToString("0.0", [System.Globalization.CultureInfo]::InvariantCulture)
}

function Format-MarkdownCell {
  param($Value)

  return ([string]$Value) -replace "\|", "\|"
}

$records = foreach ($file in $files) {
  $metadata = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Json
  $runtime = Get-RequiredString -Object $metadata -FieldPath "runtime" -SourcePath $file.FullName
  $vus = Get-RequiredNumber -Object $metadata -FieldPath "vus" -SourcePath $file.FullName
  $run = Get-RequiredNumber -Object $metadata -FieldPath "run" -SourcePath $file.FullName
  $phase = if ($null -ne $metadata.PSObject.Properties["phase"]) { [string]$metadata.phase } else { "phase3" }
  $duration = if ($null -ne $metadata.PSObject.Properties["duration"]) { [string]$metadata.duration } else { "" }
  $warmupDuration = if ($null -ne $metadata.PSObject.Properties["warmupDuration"]) { [string]$metadata.warmupDuration } else { "" }
  $k6ExitCode = if ($null -ne $metadata.PSObject.Properties["k6ExitCode"]) {
    [int](Convert-RequiredNumber -Value $metadata.k6ExitCode -FieldPath "k6ExitCode" -SourcePath $file.FullName)
  } else {
    0
  }
  $warmupK6ExitCode = if ($null -ne $metadata.PSObject.Properties["warmupK6ExitCode"]) {
    [int](Convert-RequiredNumber -Value $metadata.warmupK6ExitCode -FieldPath "warmupK6ExitCode" -SourcePath $file.FullName)
  } else {
    0
  }
  $k6Path = Resolve-RepoPath (Get-RequiredString -Object $metadata -FieldPath "k6Path" -SourcePath $file.FullName)
  $warmupK6Path = $null
  if ($null -ne $metadata.PSObject.Properties["warmupK6Path"]) {
    $warmupK6Path = Resolve-RepoPath (Get-RequiredString -Object $metadata -FieldPath "warmupK6Path" -SourcePath $file.FullName)
    if (!(Test-Path -LiteralPath $warmupK6Path)) {
      throw "Metadata references missing warmup k6 file '$warmupK6Path' from '$($file.FullName)'."
    }
  }
  $rssBeforeMb = Get-RequiredNumber -Object $metadata -FieldPath "rssBefore.rssMb" -SourcePath $file.FullName
  $rssAfterMb = Get-RequiredNumber -Object $metadata -FieldPath "rssAfter.rssMb" -SourcePath $file.FullName
  $k6 = Get-Content -Raw -LiteralPath $k6Path | ConvertFrom-Json
  $httpFailed = Get-RequiredValue -Object $k6 -FieldPath "metrics.http_req_failed" -SourcePath $k6Path

  $measuredRecord = [pscustomobject]@{
    runtime = $runtime
    vus = [int]$vus
    run = [int]$run
    phase = $phase
    duration = $duration
    warmupDuration = $warmupDuration
    p50 = Get-RequiredNumber -Object $k6 -FieldPath "metrics.http_req_duration.med" -SourcePath $k6Path
    p95 = Get-RequiredNumber -Object $k6 -FieldPath "metrics.http_req_duration.p(95)" -SourcePath $k6Path
    p99 = Get-RequiredNumber -Object $k6 -FieldPath "metrics.http_req_duration.p(99)" -SourcePath $k6Path
    rps = Get-RequiredNumber -Object $k6 -FieldPath "metrics.http_reqs.rate" -SourcePath $k6Path
    errorRate = (FailedRate -Metric $httpFailed -SourcePath $k6Path) * 100
    checkFailures = [int](Get-RequiredNumber -Object $k6 -FieldPath "metrics.checks.fails" -SourcePath $k6Path)
    k6ExitCode = $k6ExitCode
    rssBeforeMb = $rssBeforeMb
    rssAfterMb = $rssAfterMb
  }

  $measuredRecord

  if ($IncludeWarmup -and $null -ne $warmupK6Path) {
    $warmupK6 = Get-Content -Raw -LiteralPath $warmupK6Path | ConvertFrom-Json
    $warmupHttpFailed = Get-RequiredValue -Object $warmupK6 -FieldPath "metrics.http_req_failed" -SourcePath $warmupK6Path

    [pscustomobject]@{
      runtime = $runtime
      vus = [int]$vus
      run = [int]$run
      phase = "$phase-warmup"
      duration = $warmupDuration
      warmupDuration = $warmupDuration
      p50 = Get-RequiredNumber -Object $warmupK6 -FieldPath "metrics.http_req_duration.med" -SourcePath $warmupK6Path
      p95 = Get-RequiredNumber -Object $warmupK6 -FieldPath "metrics.http_req_duration.p(95)" -SourcePath $warmupK6Path
      p99 = Get-RequiredNumber -Object $warmupK6 -FieldPath "metrics.http_req_duration.p(99)" -SourcePath $warmupK6Path
      rps = Get-RequiredNumber -Object $warmupK6 -FieldPath "metrics.http_reqs.rate" -SourcePath $warmupK6Path
      errorRate = (FailedRate -Metric $warmupHttpFailed -SourcePath $warmupK6Path) * 100
      checkFailures = [int](Get-RequiredNumber -Object $warmupK6 -FieldPath "metrics.checks.fails" -SourcePath $warmupK6Path)
      k6ExitCode = $warmupK6ExitCode
      rssBeforeMb = $rssBeforeMb
      rssAfterMb = $rssAfterMb
    }
  }
}

$groups = $records | Group-Object runtime, vus, phase, duration, warmupDuration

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
    worstK6ExitCode = [int](($items | Measure-Object k6ExitCode -Maximum).Maximum)
    medianRssBeforeMb = [math]::Round((Median ([double[]]$items.rssBeforeMb)), 1)
    medianRssAfterMb = [math]::Round((Median ([double[]]$items.rssAfterMb)), 1)
    phase = $first.phase
    duration = $first.duration
    warmupDuration = $first.warmupDuration
  }
}

$sortedRows = @($rows | Sort-Object runtime, vus, phase, duration, warmupDuration)

if ($AsMarkdown) {
  $columns = @(
    "runtime",
    "vus",
    "runs",
    "medianP50",
    "medianP95",
    "medianP99",
    "medianRps",
    "worstErrorRate",
    "checkFailures",
    "worstK6ExitCode",
    "medianRssBeforeMb",
    "medianRssAfterMb",
    "phase",
    "duration",
    "warmupDuration"
  )

  "| $($columns -join " | ") |"
  "| $((@("---") * $columns.Count) -join " | ") |"

  foreach ($row in $sortedRows) {
    $values = @(
      Format-MarkdownCell $row.runtime
      Format-InvariantNumber $row.vus
      Format-InvariantNumber $row.runs
      Format-InvariantTwoDecimals $row.medianP50
      Format-InvariantTwoDecimals $row.medianP95
      Format-InvariantTwoDecimals $row.medianP99
      Format-InvariantTwoDecimals $row.medianRps
      Format-InvariantTwoDecimals $row.worstErrorRate
      Format-InvariantNumber $row.checkFailures
      Format-InvariantNumber $row.worstK6ExitCode
      Format-InvariantOneDecimal $row.medianRssBeforeMb
      Format-InvariantOneDecimal $row.medianRssAfterMb
      Format-MarkdownCell $row.phase
      Format-MarkdownCell $row.duration
      Format-MarkdownCell $row.warmupDuration
    )

    "| $($values -join " | ") |"
  }

  exit 0
}

$sortedRows |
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
    worstK6ExitCode,
    medianRssBeforeMb,
    medianRssAfterMb,
    phase,
    duration,
    warmupDuration `
    -AutoSize |
  Out-String -Width 4096
