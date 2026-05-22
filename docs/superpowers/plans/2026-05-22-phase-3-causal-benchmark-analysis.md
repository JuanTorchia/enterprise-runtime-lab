# Phase 3 Causal Benchmark Analysis Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add causal benchmark instrumentation for Phase 3: PostgreSQL query attribution, GC logs, per-run RSS, VU matrix execution, summarization, and report updates.

**Architecture:** Keep the application code stable and add observability around the packaged runtimes. The Phase 3 runner starts one runtime at a time, resets database/query stats per measured run, runs k6 with explicit VUs, captures RSS/GC/Postgres evidence, and writes raw files with deterministic names.

**Tech Stack:** PowerShell scripts, Docker Compose, PostgreSQL 16 with `pg_stat_statements`, Maven-packaged Spring Boot/Jakarta runtimes, k6 Docker image, Java GC unified logging.

---

## File Structure

- Modify `docker-compose.yml`: enable `pg_stat_statements` at PostgreSQL startup.
- Modify `shared/db/migrations/V1__initial_schema.sql`: create `pg_stat_statements` extension with `IF NOT EXISTS`.
- Modify `scripts/init-db.ps1`: verify extension availability after seed.
- Modify `scripts/capture-postgres-stats.ps1`: add strict mode and reset support.
- Modify `scripts/run-packaged-app.ps1`: accept optional JVM args and pass them before `-jar`.
- Modify `scripts/run-k6.ps1`: expose `-Vus` and `-Duration` as k6 env vars.
- Create `scripts/capture-runtime-rss.ps1`: capture Java descendant RSS for a runner process.
- Create `scripts/run-phase3-matrix.ps1`: orchestrate runtime/VU/run matrix.
- Create `scripts/summarize-phase3-results.ps1`: summarize Phase 3 raw files.
- Modify `shared/report/2026-05-runtime-lab-report.md`: add Phase 3 causal analysis after raw runs exist.

## Task 1: PostgreSQL Observability Gate

**Files:**
- Modify: `docker-compose.yml`
- Modify: `shared/db/migrations/V1__initial_schema.sql`
- Modify: `scripts/init-db.ps1`
- Modify: `scripts/capture-postgres-stats.ps1`

- [ ] **Step 1: Update Docker Compose to preload pg_stat_statements**

In `docker-compose.yml`, add the command under `postgres`:

```yaml
    command: ["postgres", "-c", "shared_preload_libraries=pg_stat_statements", "-c", "pg_stat_statements.track=all"]
```

Expected service block:

```yaml
services:
  postgres:
    image: postgres:16-alpine
    container_name: enterprise-runtime-lab-postgres
    command: ["postgres", "-c", "shared_preload_libraries=pg_stat_statements", "-c", "pg_stat_statements.track=all"]
    environment:
      POSTGRES_DB: shipments
      POSTGRES_USER: shipments
      POSTGRES_PASSWORD: shipments
```

- [ ] **Step 2: Ensure migration creates the extension**

At the top of `shared/db/migrations/V1__initial_schema.sql`, after `CREATE EXTENSION IF NOT EXISTS pgcrypto;`, add:

```sql
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
```

- [ ] **Step 3: Add init-db verification**

In `scripts/init-db.ps1`, after the seed and count query, add:

```powershell
$pgStatStatementsCheck = docker exec enterprise-runtime-lab-postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments -At -c "SELECT CASE WHEN to_regclass('pg_stat_statements') IS NULL THEN 'missing' ELSE 'available' END;"
Assert-NativeSuccess "pg_stat_statements availability query"
if (($pgStatStatementsCheck -join "").Trim() -ne "available") {
  throw "pg_stat_statements is not available. Recreate the PostgreSQL container so shared_preload_libraries takes effect."
}
```

- [ ] **Step 4: Make stats capture strict and resettable**

Replace the parameter block in `scripts/capture-postgres-stats.ps1` with:

```powershell
param(
  [string]$OutputPath = "shared\report\raw\postgres-query-stats.txt",
  [switch]$Reset,
  [switch]$Strict
)
```

After resolving `$fullOutputPath`, add:

```powershell
function Invoke-PostgresScalar {
  param([string]$Sql)

  $output = docker compose -p enterprise-runtime-lab exec -T postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments -At -c $Sql 2>&1
  if ($LASTEXITCODE -ne 0) {
    throw "PostgreSQL command failed: $($output -join ' ')"
  }
  return ($output -join "").Trim()
}
```

Replace non-strict unavailable handling with:

```powershell
try {
  $availability = Invoke-PostgresScalar "SELECT CASE WHEN to_regclass('pg_stat_statements') IS NULL THEN 'unavailable' ELSE 'available' END;"
  if ($availability -ne "available") {
    throw "The pg_stat_statements relation is not available in the shipments database."
  }

  if ($Reset) {
    Invoke-PostgresScalar "SELECT pg_stat_statements_reset();" | Out-Null
    "pg_stat_statements reset at $((Get-Date).ToUniversalTime().ToString("o"))" | Set-Content -Path $fullOutputPath
    exit 0
  }
} catch {
  if ($Strict) {
    throw
  }
  Write-UnavailableNote $_.Exception.Message
  exit 0
}
```

Keep the existing stats query, but wrap its failure the same way:

```powershell
if ($LASTEXITCODE -ne 0) {
  if ($Strict) {
    throw "Could not query pg_stat_statements: $($statsOutput -join ' ')"
  }
  Write-UnavailableNote "Could not query pg_stat_statements: $($statsOutput -join ' ')"
  exit 0
}
```

- [ ] **Step 5: Verify PostgreSQL extension**

Run:

```powershell
docker compose -p enterprise-runtime-lab down
.\scripts\init-db.ps1 -Dataset small
.\scripts\capture-postgres-stats.ps1 -OutputPath shared\report\raw\smoke-postgres-stats.txt -Strict
```

Expected:

- `init-db` completes.
- `smoke-postgres-stats.txt` contains a `pg_stat_statements` table, not an unavailable note.

- [ ] **Step 6: Clean smoke artifact and commit**

Run:

```powershell
Remove-Item -LiteralPath shared\report\raw\smoke-postgres-stats.txt
git add docker-compose.yml shared/db/migrations/V1__initial_schema.sql scripts/init-db.ps1 scripts/capture-postgres-stats.ps1
git commit -m "feat: enable postgres query attribution"
```

## Task 2: Runtime and k6 Instrumentation Hooks

**Files:**
- Modify: `scripts/run-packaged-app.ps1`
- Modify: `scripts/run-k6.ps1`
- Create: `scripts/capture-runtime-rss.ps1`

- [ ] **Step 1: Add JVM argument support to packaged runner**

Change the parameter block in `scripts/run-packaged-app.ps1` to:

```powershell
param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro")]
  [string]$Runtime = "spring-boot",
  [int]$Port = 8080,
  [string[]]$JvmArgs = @()
)
```

For each `java` invocation, insert `@JvmArgs` before runtime-specific system properties or `-jar`.

Spring Boot:

```powershell
java @JvmArgs -jar $jar "--server.port=$Port"
```

Embedded GlassFish:

```powershell
java @JvmArgs "-Dshipment.db.url=jdbc:postgresql://localhost:55432/shipments" `
  "-Dshipment.db.user=shipments" `
  "-Dshipment.db.password=shipments" `
  -jar $jar "--httpPort=$Port" $war
```

Payara Micro:

```powershell
java @JvmArgs "-Dshipment.db.url=jdbc:postgresql://localhost:55432/shipments" `
  "-Dshipment.db.user=shipments" `
  "-Dshipment.db.password=shipments" `
  -jar $jar "--port" $Port "--noCluster" "--contextroot" "/" "--deploy" $war
```

- [ ] **Step 2: Add VUS and duration to k6 wrapper**

Change the parameter block in `scripts/run-k6.ps1` to include:

```powershell
  [int]$Vus = 10,
  [string]$Duration = "30s",
```

Update Docker k6 command:

```powershell
docker run --rm -i -v ${root}:/work -w /work grafana/k6 run --summary-export $dockerSummaryPath -e BASE_URL=$BaseUrl -e OPERATIONS_LIMIT=$OperationsLimit -e VUS=$Vus -e DURATION=$Duration $relativeScript
```

Update local k6 command:

```powershell
k6 run --summary-export $SummaryPath -e BASE_URL=$BaseUrl -e OPERATIONS_LIMIT=$OperationsLimit -e VUS=$Vus -e DURATION=$Duration $script
```

- [ ] **Step 3: Create RSS capture script**

Create `scripts/capture-runtime-rss.ps1`:

```powershell
param(
  [int]$RootProcessId,
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro")]
  [string]$Runtime,
  [int]$Port
)

$ErrorActionPreference = "Stop"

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

[pscustomobject]@{
  runtime = $Runtime
  port = $Port
  rootProcessId = $RootProcessId
  javaProcessCount = @($javaProcesses).Count
  rssMb = [math]::Round($rssBytes / 1MB, 1)
  sampledAt = (Get-Date).ToUniversalTime().ToString("o")
  processes = $processes
} | ConvertTo-Json -Depth 5
```

- [ ] **Step 4: Verify wrappers compile**

Run:

```powershell
powershell -NoProfile -File .\scripts\run-k6.ps1 -Scenario realistic-operational-day -BaseUrl http://localhost:1 -SummaryPath shared\report\raw\smoke-k6-wrapper.json -Vus 1 -Duration 1s -UseDocker
```

Expected: command may fail because no runtime is listening, but k6 receives `VUS=1` and `DURATION=1s`; no PowerShell parameter binding errors occur.

Run:

```powershell
powershell -NoProfile -File .\scripts\capture-runtime-rss.ps1 -RootProcessId $PID -Runtime spring-boot -Port 18080
```

Expected: JSON output with `rssMb`.

- [ ] **Step 5: Clean smoke artifact and commit**

Run:

```powershell
Remove-Item -LiteralPath shared\report\raw\smoke-k6-wrapper.json -ErrorAction SilentlyContinue
git add scripts/run-packaged-app.ps1 scripts/run-k6.ps1 scripts/capture-runtime-rss.ps1
git commit -m "feat: add runtime benchmark instrumentation hooks"
```

## Task 3: Phase 3 Matrix Runner

**Files:**
- Create: `scripts/run-phase3-matrix.ps1`

- [ ] **Step 1: Create matrix runner**

Create `scripts/run-phase3-matrix.ps1`:

```powershell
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
$rawRoot = Join-Path $root "shared\report\raw"
New-Item -ItemType Directory -Force -Path $rawRoot | Out-Null

$runtimeConfigs = @{
  "spring-boot" = @{ Port = 18080 }
  "embedded-glassfish" = @{ Port = 18081 }
  "payara-micro" = @{ Port = 18082 }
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
    [int]$TimeoutSeconds = 120
  )

  $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
  $healthUrl = "http://localhost:$Port/ready"
  $lastObserved = "no response observed"

  while ((Get-Date) -lt $deadline) {
    try {
      $response = Invoke-WebRequest -UseBasicParsing -Uri $healthUrl -TimeoutSec 2
      if ($response.StatusCode -eq 200) {
        return
      }
      $lastObserved = "HTTP status $($response.StatusCode)"
    } catch {
      $lastObserved = $_.Exception.Message
    }
    Start-Sleep -Milliseconds 250
  }

  throw "$RuntimeName did not become ready within $TimeoutSeconds seconds. Last observed: $lastObserved"
}

function Assert-NewFile {
  param([string]$Path)

  if ((Test-Path $Path) -and -not $Force) {
    throw "Output already exists: $Path. Use -Force to overwrite intentionally."
  }
}

function Invoke-Native {
  param(
    [scriptblock]$Command,
    [string]$Step
  )

  & $Command
  if ($LASTEXITCODE -ne 0) {
    throw "$Step failed with exit code $LASTEXITCODE"
  }
}

$selectedRuntimes = if ($Runtime -eq "all") { @("spring-boot", "embedded-glassfish", "payara-micro") } else { @($Runtime) }

foreach ($runtimeName in $selectedRuntimes) {
  $port = [int]$runtimeConfigs[$runtimeName].Port
  $runtimeLogPrefix = "$DateStamp-$runtimeName-$Dataset-$Scenario"
  $runtimeGcLog = Join-Path $rawRoot "$runtimeLogPrefix-runtime-gc.log"
  if (Test-Path $runtimeGcLog) {
    if ($Force) {
      Remove-Item -LiteralPath $runtimeGcLog
    } else {
      throw "GC log already exists: $runtimeGcLog. Use -Force to overwrite intentionally."
    }
  }

  $jvmArgs = @("-Xlog:gc*:file=$runtimeGcLog`:time,uptime,level,tags")
  $process = Start-Process -FilePath "powershell" `
    -ArgumentList @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "scripts\run-packaged-app.ps1", "-Runtime", $runtimeName, "-Port", "$port", "-JvmArgs") + $jvmArgs `
    -WorkingDirectory $root `
    -PassThru `
    -WindowStyle Hidden

  try {
    Wait-Ready -RuntimeName $runtimeName -Port $port

    foreach ($vus in $VuLevels) {
      for ($run = 1; $run -le $Runs; $run++) {
        $prefix = "$DateStamp-$runtimeName-$Dataset-$Scenario-vu-$vus-run-$run"
        $k6Path = Join-Path $rawRoot "$prefix-k6.json"
        $metadataPath = Join-Path $rawRoot "$prefix-metadata.json"
        $postgresStatsPath = Join-Path $rawRoot "$prefix-postgres-stats.txt"

        Assert-NewFile $k6Path
        Assert-NewFile $metadataPath
        Assert-NewFile $postgresStatsPath

        Invoke-Native { & "$PSScriptRoot\init-db.ps1" -Dataset $Dataset } "database init"
        Invoke-Native { & "$PSScriptRoot\capture-postgres-stats.ps1" -OutputPath (Join-Path $rawRoot "$prefix-postgres-reset.txt") -Reset -Strict } "pg_stat_statements reset"

        $rssBefore = & "$PSScriptRoot\capture-runtime-rss.ps1" -RootProcessId $process.Id -Runtime $runtimeName -Port $port | ConvertFrom-Json

        $k6Args = @(
          "-Scenario", $Scenario,
          "-BaseUrl", "http://host.docker.internal:$port",
          "-SummaryPath", $k6Path,
          "-OperationsLimit", "100",
          "-Vus", "$vus",
          "-Duration", $Duration
        )
        if ($UseDockerK6) {
          $k6Args += "-UseDocker"
        }

        Invoke-Native { & "$PSScriptRoot\run-k6.ps1" @k6Args } "k6 run"

        $rssAfter = & "$PSScriptRoot\capture-runtime-rss.ps1" -RootProcessId $process.Id -Runtime $runtimeName -Port $port | ConvertFrom-Json
        Invoke-Native { & "$PSScriptRoot\capture-postgres-stats.ps1" -OutputPath $postgresStatsPath -Strict } "postgres stats capture"

        [pscustomobject]@{
          runtime = $runtimeName
          port = $port
          dataset = $Dataset
          scenario = $Scenario
          vus = $vus
          run = $run
          duration = $Duration
          k6Path = Resolve-Path -Path $k6Path -Relative
          postgresStatsPath = Resolve-Path -Path $postgresStatsPath -Relative
          gcLogPath = Resolve-Path -Path $runtimeGcLog -Relative
          rssBefore = $rssBefore
          rssAfter = $rssAfter
          measuredAt = (Get-Date).ToUniversalTime().ToString("o")
        } | ConvertTo-Json -Depth 8 | Set-Content -Path $metadataPath
      }
    }
  } finally {
    Stop-ProcessTree -RootProcessId $process.Id
  }
}
```

- [ ] **Step 2: Verify parameter binding**

Run:

```powershell
Get-Command .\scripts\run-phase3-matrix.ps1
```

Expected: PowerShell resolves the script.

- [ ] **Step 3: Commit**

Run:

```powershell
git add scripts/run-phase3-matrix.ps1
git commit -m "feat: add phase 3 benchmark matrix runner"
```

## Task 4: Phase 3 Summarizer

**Files:**
- Create: `scripts/summarize-phase3-results.ps1`

- [ ] **Step 1: Create summarizer**

Create `scripts/summarize-phase3-results.ps1`:

```powershell
param(
  [string]$Pattern = "shared\report\raw\2026-05-22-*-large-realistic-operational-day-vu-*-run-*-metadata.json"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$files = Get-ChildItem -Path (Join-Path $root $Pattern) | Sort-Object Name

function Median {
  param([double[]]$Values)

  if ($Values.Count -eq 0) {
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

  if ($null -ne $Metric.rate) {
    return [double]$Metric.rate
  }
  if ($null -ne $Metric.value) {
    return [double]$Metric.value
  }
  return 0
}

$records = foreach ($file in $files) {
  $metadata = Get-Content -Raw $file.FullName | ConvertFrom-Json
  $k6Path = Join-Path $root ($metadata.k6Path -replace "^\.[\\/]", "")
  $k6 = Get-Content -Raw $k6Path | ConvertFrom-Json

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
    postgresStatsPath = $metadata.postgresStatsPath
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
    checkFailures = ($items | Measure-Object checkFailures -Sum).Sum
    medianRssBeforeMb = [math]::Round((Median ([double[]]$items.rssBeforeMb)), 1)
    medianRssAfterMb = [math]::Round((Median ([double[]]$items.rssAfterMb)), 1)
  }
}

$rows | Sort-Object runtime, vus | Format-Table -AutoSize
```

- [ ] **Step 2: Verify empty behavior**

Run:

```powershell
.\scripts\summarize-phase3-results.ps1
```

Expected before raw files exist: no table rows and no exception.

- [ ] **Step 3: Commit**

Run:

```powershell
git add scripts/summarize-phase3-results.ps1
git commit -m "feat: add phase 3 result summarizer"
```

## Task 5: Smoke Execute One Runtime

**Files:**
- Add raw files under `shared/report/raw/`

- [ ] **Step 1: Prepare runtimes**

Run:

```powershell
.\scripts\prepare-runtimes.ps1
```

Expected: Maven packages all apps and downloads GlassFish/Payara jars.

- [ ] **Step 2: Run one-runtime smoke matrix**

Run:

```powershell
.\scripts\run-phase3-matrix.ps1 -Runtime spring-boot -VuLevels 10 -Runs 1 -Duration 15s -UseDockerK6
```

Expected raw files:

```text
shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-vu-10-run-1-k6.json
shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-vu-10-run-1-metadata.json
shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-vu-10-run-1-postgres-stats.txt
shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-runtime-gc.log
```

- [ ] **Step 3: Summarize smoke output**

Run:

```powershell
.\scripts\summarize-phase3-results.ps1
```

Expected: one row for `spring-boot` at `10` VUs.

- [ ] **Step 4: Commit smoke evidence**

Run:

```powershell
git add shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-vu-10-run-1-k6.json shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-vu-10-run-1-metadata.json shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-vu-10-run-1-postgres-stats.txt shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-runtime-gc.log
git commit -m "test: record phase 3 smoke benchmark"
```

## Task 6: Full Matrix Execution

**Files:**
- Add raw files under `shared/report/raw/`

- [ ] **Step 1: Run full matrix**

Run:

```powershell
.\scripts\run-phase3-matrix.ps1 -Runtime all -VuLevels 10,25,50,100 -Runs 3 -Duration 30s -UseDockerK6
```

Expected:

- 36 k6 JSON files.
- 36 metadata JSON files.
- 36 PostgreSQL stats files.
- 3 runtime GC logs.
- No overwrite without `-Force`.
- k6 exits non-zero if checks fail.

- [ ] **Step 2: Summarize full matrix**

Run:

```powershell
.\scripts\summarize-phase3-results.ps1
```

Expected: 12 rows, one per runtime/VU pair.

- [ ] **Step 3: Commit raw evidence**

Run:

```powershell
git add shared/report/raw/2026-05-22-*-large-realistic-operational-day-vu-*-run-*-k6.json shared/report/raw/2026-05-22-*-large-realistic-operational-day-vu-*-run-*-metadata.json shared/report/raw/2026-05-22-*-large-realistic-operational-day-vu-*-run-*-postgres-stats.txt shared/report/raw/2026-05-22-*-large-realistic-operational-day-runtime-gc.log
git commit -m "test: record phase 3 benchmark matrix"
```

## Task 7: Report Phase 3 Results

**Files:**
- Modify: `shared/report/2026-05-runtime-lab-report.md`

- [ ] **Step 1: Add Phase 3 section**

Add a new section after Phase 2:

```markdown
## 5.2 Phase 3 Causal Analysis

Phase 3 keeps the Phase 2 application and scenario stable, then adds PostgreSQL query attribution, before/after RSS sampling, JVM GC logs, and a VU matrix at 10, 25, 50, and 100 VUs.

| Runtime | VUs | Runs | Median p95 | Median p99 | Median throughput | Median RSS before | Median RSS after | Check failures |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
```

Fill the table from `.\scripts\summarize-phase3-results.ps1`.

- [ ] **Step 2: Add database attribution**

Below the matrix table, add a short subsection:

```markdown
### Database Attribution

`pg_stat_statements` was enabled for Phase 3 and reset before each measured run. The raw top-query snapshots are stored beside each k6 summary under `shared/report/raw/`.
```

Add concrete observations from the generated stats files. Do not claim causality unless the query timings support it.

- [ ] **Step 3: Add runtime attribution**

Add a short subsection:

```markdown
### Runtime Attribution

RSS was sampled before and after each k6 run. GC logs were captured per runtime process. The report treats these as local workstation observations, not production memory claims.
```

Add observations from metadata and GC logs.

- [ ] **Step 4: Update limitations and next plan**

Update limitations:

```markdown
- Phase 3 adds DB query attribution, before/after RSS, and GC logs, but still runs on one workstation with short 30-second samples.
```

Update next plan:

```markdown
Recommended next plan: rerun the strongest and weakest runtime configurations with longer durations, fixed warmup, and independent environment replication.
```

- [ ] **Step 5: Verify report and commit**

Run:

```powershell
git diff --check
git add shared/report/2026-05-runtime-lab-report.md
git commit -m "docs: report phase 3 causal benchmark analysis"
```

## Task 8: Final Verification and Review

**Files:**
- No planned edits unless review finds issues.

- [ ] **Step 1: Run full test suite**

Run:

```powershell
mvn -q test
```

Expected: all tests pass.

- [ ] **Step 2: Verify k6 scenario parses**

Run:

```powershell
docker run --rm -i -v ${PWD}:/work -w /work grafana/k6 inspect shared/benchmark/k6/realistic-operational-day.js
```

Expected: JSON options output includes:

```json
"checks": [
  "rate==1"
]
```

- [ ] **Step 3: Verify summarizer**

Run:

```powershell
.\scripts\summarize-phase3-results.ps1
```

Expected: rows for each runtime/VU pair generated by Task 6.

- [ ] **Step 4: Request final code review**

Dispatch a code-review subagent over:

```powershell
git diff jtorchia/phase-2-realistic-benchmark..HEAD
```

Reviewer focus:

- Does Phase 3 preserve app behavior?
- Does `pg_stat_statements` fail fast when unavailable?
- Do raw files avoid accidental overwrite?
- Does metadata accurately link k6, DB stats, RSS, and GC logs?
- Does the report avoid overclaiming?

- [ ] **Step 5: Fix review findings or document accepted residual risk**

If reviewer reports critical or important issues, fix and commit:

```powershell
git add <changed-files>
git commit -m "fix: address phase 3 review findings"
```

- [ ] **Step 6: Final status**

Run:

```powershell
git status --short
git log --oneline -8
```

Expected: clean worktree and recent Phase 3 commits visible.

## Self-Review

- Spec coverage: all accepted Phase 3 requirements map to tasks: PostgreSQL attribution, JVM args/GC, RSS, VU matrix, summarizer, report, final review.
- Marker scan: no unresolved markers or vague implementation-only notes remain.
- Type consistency: scripts consistently use `Runtime`, `VuLevels`, `Runs`, `Dataset`, `Scenario`, `DateStamp`, and `Duration`.
- Scope check: no application endpoint changes are included; benchmark target remains stable.
