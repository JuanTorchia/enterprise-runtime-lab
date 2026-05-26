# Phase 4 Local Fairness Benchmark Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a Phase 4 local fairness benchmark run with supported-JDK preflight, separated warmup, longer measured runs, fixed JVM budget, explicit pool metadata, Phase 4 summary output, raw evidence, and report updates.

**Architecture:** Reuse the Phase 3 observability pipeline and add Phase 4-specific runner/summary behavior rather than mutating Phase 3 evidence semantics. Runtime launch remains packaged-process based; the runner owns warmup, measurement, resets, metadata, and evidence publication. Reporting treats Phase 4 as the article-ready local run and leaves external replication to Phase 5.

**Tech Stack:** PowerShell scripts, Docker Compose, PostgreSQL 16 with `pg_stat_statements`, Java packaged runtimes, HikariCP, k6 Docker image, JVM GC unified logging, Markdown report artifacts.

---

## File Structure

- Modify `scripts/run-packaged-app.ps1`: pass explicit DB pool system properties for Jakarta runtimes and allow JVM args already supported by Phase 3.
- Create `scripts/get-phase4-environment.ps1`: capture Java version, PostgreSQL version, PostgreSQL `/dev/shm`, pool settings, JVM args, and runner config as JSON.
- Create `scripts/test-phase4-jdk-preflight.ps1`: launch Payara with selected JVM args, fail if unsupported-JDK warning remains, and preserve preflight logs.
- Create `scripts/run-phase4-fairness-matrix.ps1`: Phase 4 runner with warmup k6, post-warmup reset, measured k6, RSS, DB stats, metadata, and rollback-safe publishing.
- Modify `scripts/summarize-phase3-results.ps1`: generalize naming so it can summarize Phase 4 metadata patterns without changing Phase 3 defaults.
- Modify `shared/report/2026-05-runtime-lab-report.md`: add `## 5.3 Phase 4 Local Fairness Run` after raw Phase 4 evidence exists.
- Add raw Phase 4 files under `shared/report/raw/`.

## Shared Defaults

Use these defaults consistently unless a task explicitly overrides them:

```powershell
$DateStamp = "2026-05-22"
$Dataset = "large"
$Scenario = "realistic-operational-day"
$VuLevels = @(25, 100)
$Runs = 3
$WarmupDuration = "60s"
$Duration = "180s"
$OperationsLimit = 100
$JvmArgs = @("-Xms512m", "-Xmx512m")
$PoolSettings = @{
  maximumPoolSize = 20
  minimumIdle = 5
  connectionTimeoutMs = 30000
  idleTimeoutMs = 600000
  maxLifetimeMs = 1800000
}
```

## Task 1: Pool and Environment Metadata Hooks

**Files:**
- Modify: `scripts/run-packaged-app.ps1`
- Modify: `apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/PostgresDataSourceProvider.java`
- Modify: `apps/embedded-glassfish/src/test/java/dev/juanchi/lab/glassfish/PostgresDataSourceProviderTest.java`
- Modify: `apps/payara-micro/src/main/java/dev/juanchi/lab/payara/PostgresDataSourceProvider.java`
- Modify: `apps/payara-micro/src/test/java/dev/juanchi/lab/payara/PostgresDataSourceProviderTest.java`
- Create: `scripts/get-phase4-environment.ps1`

- [ ] **Step 1: Add DB pool parameters to packaged runner**

In `scripts/run-packaged-app.ps1`, extend the parameter block:

```powershell
param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro")]
  [string]$Runtime = "spring-boot",
  [int]$Port = 8080,
  [string[]]$JvmArgs = @(),
  [string]$JvmArgsBase64 = "",
  [int]$DbPoolMax = 20,
  [int]$DbPoolMinIdle = 5,
  [int]$DbConnectionTimeoutMs = 30000,
  [int]$DbIdleTimeoutMs = 600000,
  [int]$DbMaxLifetimeMs = 1800000
)
```

After the `JvmArgsBase64` block, add:

```powershell
$jakartaDbProperties = @(
  "-Dshipment.db.url=jdbc:postgresql://localhost:55432/shipments",
  "-Dshipment.db.user=shipments",
  "-Dshipment.db.password=shipments",
  "-Dshipment.db.pool.max=$DbPoolMax",
  "-Dshipment.db.pool.minIdle=$DbPoolMinIdle",
  "-Dshipment.db.pool.connectionTimeoutMs=$DbConnectionTimeoutMs",
  "-Dshipment.db.pool.idleTimeoutMs=$DbIdleTimeoutMs",
  "-Dshipment.db.pool.maxLifetimeMs=$DbMaxLifetimeMs"
)
```

Replace duplicated Embedded GlassFish and Payara DB property argument lists with `@jakartaDbProperties`.

Spring Boot already uses its own datasource config; do not add Spring Boot pool flags in this step. Phase 4 metadata will record that Jakarta runtimes use explicit Hikari properties while Spring Boot remains framework-configured.

- [ ] **Step 2: Add Jakarta provider support for timeout pool properties**

In both `apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/PostgresDataSourceProvider.java` and `apps/payara-micro/src/main/java/dev/juanchi/lab/payara/PostgresDataSourceProvider.java`, add these setters after `setMinimumIdle(...)`:

```java
config.setConnectionTimeout(longConfigValue("shipment.db.pool.connectionTimeoutMs", "SHIPMENT_DB_POOL_CONNECTION_TIMEOUT_MS", 30000));
config.setIdleTimeout(longConfigValue("shipment.db.pool.idleTimeoutMs", "SHIPMENT_DB_POOL_IDLE_TIMEOUT_MS", 600000));
config.setMaxLifetime(longConfigValue("shipment.db.pool.maxLifetimeMs", "SHIPMENT_DB_POOL_MAX_LIFETIME_MS", 1800000));
```

Add this helper below `integerConfigValue(...)` in both files:

```java
private static long longConfigValue(String propertyName, String envName, long defaultValue) {
  var rawValue = configValue(propertyName, envName, Long.toString(defaultValue));
  try {
    return Long.parseLong(rawValue);
  } catch (NumberFormatException exception) {
    throw new IllegalArgumentException("Invalid long configuration for " + propertyName + ": " + rawValue, exception);
  }
}
```

- [ ] **Step 3: Update Jakarta provider tests**

In both `PostgresDataSourceProviderTest.java` files, set the extra properties:

```java
System.setProperty("shipment.db.pool.minIdle", "3");
System.setProperty("shipment.db.pool.connectionTimeoutMs", "12345");
System.setProperty("shipment.db.pool.idleTimeoutMs", "23456");
System.setProperty("shipment.db.pool.maxLifetimeMs", "34567");
```

Add assertions after `assertEquals(7, config.getMaximumPoolSize());`:

```java
assertEquals(3, config.getMinimumIdle());
assertEquals(12345, config.getConnectionTimeout());
assertEquals(23456, config.getIdleTimeout());
assertEquals(34567, config.getMaxLifetime());
```

Add matching cleanup in `finally`:

```java
System.clearProperty("shipment.db.pool.minIdle");
System.clearProperty("shipment.db.pool.connectionTimeoutMs");
System.clearProperty("shipment.db.pool.idleTimeoutMs");
System.clearProperty("shipment.db.pool.maxLifetimeMs");
```

- [ ] **Step 4: Verify provider tests**

Run:

```powershell
mvn -q -pl apps/embedded-glassfish,apps/payara-micro -Dtest=PostgresDataSourceProviderTest test
```

Expected:

- Exit 0.

- [ ] **Step 5: Verify runner parameter binding**

Run:

```powershell
Get-Command .\scripts\run-packaged-app.ps1
powershell -NoProfile -File .\scripts\run-packaged-app.ps1 -Runtime spring-boot -Port 1 -JvmArgsBase64 "" -DbPoolMax 20
```

Expected:

- `Get-Command` resolves the script.
- The second command may fail because the packaged JAR is not running or port is invalid, but it must not fail with parameter binding errors.

- [ ] **Step 6: Create environment capture script**

Create `scripts/get-phase4-environment.ps1`:

```powershell
param(
  [string[]]$JvmArgs = @("-Xms512m", "-Xmx512m"),
  [int]$DbPoolMax = 20,
  [int]$DbPoolMinIdle = 5,
  [int]$DbConnectionTimeoutMs = 30000,
  [int]$DbIdleTimeoutMs = 600000,
  [int]$DbMaxLifetimeMs = 1800000
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$composeFile = Join-Path $root "docker-compose.yml"

function Invoke-Capture {
  param(
    [scriptblock]$Command,
    [string]$Step
  )

  $output = & $Command 2>&1
  if ($LASTEXITCODE -ne 0) {
    throw "$Step failed: $($output -join ' ')"
  }
  return @($output)
}

$javaVersion = Invoke-Capture { java -version } "java -version"
$postgresVersion = Invoke-Capture {
  docker compose -f $composeFile -p enterprise-runtime-lab exec -T postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments -At -c "SHOW server_version;"
} "PostgreSQL version capture"

$postgresSharedMemory = Invoke-Capture {
  docker inspect enterprise-runtime-lab-postgres --format "{{.HostConfig.ShmSize}}"
} "PostgreSQL shared memory capture"

[pscustomobject]@{
  capturedAt = (Get-Date).ToUniversalTime().ToString("o")
  javaVersion = $javaVersion
  postgresVersion = ($postgresVersion -join "").Trim()
  postgresSharedMemoryBytes = [int64](($postgresSharedMemory -join "").Trim())
  jvmArgs = $JvmArgs
  poolSettings = [pscustomobject]@{
    maximumPoolSize = $DbPoolMax
    minimumIdle = $DbPoolMinIdle
    connectionTimeoutMs = $DbConnectionTimeoutMs
    idleTimeoutMs = $DbIdleTimeoutMs
    maxLifetimeMs = $DbMaxLifetimeMs
  }
} | ConvertTo-Json -Depth 6
```

- [ ] **Step 7: Verify environment capture**

Run:

```powershell
.\scripts\init-db.ps1 -Dataset small
.\scripts\get-phase4-environment.ps1
```

Expected:

- JSON output includes `javaVersion`, `postgresVersion`, `postgresSharedMemoryBytes`, `jvmArgs`, and `poolSettings`.

- [ ] **Step 8: Commit Task 1**

Run:

```powershell
git add scripts/run-packaged-app.ps1 scripts/get-phase4-environment.ps1 apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/PostgresDataSourceProvider.java apps/embedded-glassfish/src/test/java/dev/juanchi/lab/glassfish/PostgresDataSourceProviderTest.java apps/payara-micro/src/main/java/dev/juanchi/lab/payara/PostgresDataSourceProvider.java apps/payara-micro/src/test/java/dev/juanchi/lab/payara/PostgresDataSourceProviderTest.java
git commit -m "feat: add phase 4 environment metadata hooks"
```

## Task 2: Phase 4 JDK Preflight

**Files:**
- Create: `scripts/test-phase4-jdk-preflight.ps1`

- [ ] **Step 1: Create preflight script**

Create `scripts/test-phase4-jdk-preflight.ps1`:

```powershell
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

foreach ($path in @($stdoutPath, $stderrPath, $gcPath, $metadataPath)) {
  if ((Test-Path -LiteralPath $path) -and !$Force) {
    throw "Output already exists: $path. Use -Force to overwrite intentionally."
  }
}

function Get-DescendantProcesses {
  param([int]$ParentProcessId)
  $allProcesses = Get-CimInstance Win32_Process
  $pending = @($ParentProcessId)
  $descendants = @()
  while ($pending.Count -gt 0) {
    $current = $pending[0]
    $pending = if ($pending.Count -eq 1) { @() } else { $pending[1..($pending.Count - 1)] }
    foreach ($child in ($allProcesses | Where-Object { $_.ParentProcessId -eq $current })) {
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
  param([int]$Port, [System.Diagnostics.Process]$Process, [int]$TimeoutSeconds = 120)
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
      Start-Sleep -Milliseconds 250
    }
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
  $rootUri = [System.Uri]::new($fullRoot)
  $pathUri = [System.Uri]::new($fullPath)
  return [System.Uri]::UnescapeDataString($rootUri.MakeRelativeUri($pathUri).ToString()).Replace("\", "/")
}

& "$PSScriptRoot\init-db.ps1" -Dataset small
if ($LASTEXITCODE -ne 0) {
  throw "init-db preflight failed."
}

$gcJvmArg = "-Xlog:gc*:file=$($gcPath.Replace('\', '/')):time,uptime,level,tags"
$allJvmArgs = @($JvmArgs) + @($gcJvmArg)
$jvmArgsJson = ConvertTo-Json -InputObject $allJvmArgs -Compress
$jvmArgsBase64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($jvmArgsJson))

$runner = Join-Path $root "scripts\run-packaged-app.ps1"
$process = Start-Process -FilePath "powershell" `
  -ArgumentList @(
    "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $runner,
    "-Runtime", "payara-micro",
    "-Port", "$Port",
    "-JvmArgsBase64", $jvmArgsBase64
  ) `
  -WorkingDirectory $root `
  -PassThru `
  -RedirectStandardOutput $stdoutPath `
  -RedirectStandardError $stderrPath `
  -WindowStyle Hidden

try {
  Wait-Ready -Port $Port -Process $process
  Start-Sleep -Seconds 2
} finally {
  Stop-ProcessTree -RootProcessId $process.Id
}

$stderr = if (Test-Path -LiteralPath $stderrPath) { Get-Content -Raw -LiteralPath $stderrPath } else { "" }
$unsupportedPattern = "unsupported JDK|unsupported Java|not supported"
$unsupportedJdkDetected = $stderr -match $unsupportedPattern

[pscustomobject]@{
  runtime = "payara-micro"
  port = $Port
  jvmArgs = $allJvmArgs
  unsupportedJdkDetected = [bool]$unsupportedJdkDetected
  runtimeStdoutPath = ConvertTo-RelativePath $stdoutPath
  runtimeStderrPath = ConvertTo-RelativePath $stderrPath
  gcLogPath = ConvertTo-RelativePath $gcPath
  checkedAt = (Get-Date).ToUniversalTime().ToString("o")
} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $metadataPath

if ($unsupportedJdkDetected) {
  throw "Payara Micro still reports an unsupported JDK. See $stderrPath"
}
```

- [ ] **Step 2: Verify expected preflight behavior**

Run:

```powershell
.\scripts\prepare-runtimes.ps1
.\scripts\test-phase4-jdk-preflight.ps1 -Force
```

Expected:

- If the current machine still uses an unsupported JDK for Payara, the script fails with `Payara Micro still reports an unsupported JDK`.
- If a supported JDK is active, it exits 0 and writes metadata with `unsupportedJdkDetected: false`.

If the script fails because Payara reports unsupported JDK, do not weaken the script. Record the result and stop Task 2 as blocked until the JDK is changed.

- [ ] **Step 3: Commit Task 2**

If the script was created and parameter parsing is verified, commit it even if the actual JDK preflight is blocked by the current machine:

```powershell
git add scripts/test-phase4-jdk-preflight.ps1 shared/report/raw/2026-05-22-phase4-payara-jdk-preflight-large-realistic-operational-day-*.log shared/report/raw/2026-05-22-phase4-payara-jdk-preflight-large-realistic-operational-day-metadata.json
git commit -m "feat: add phase 4 jdk preflight"
```

## Task 3: Phase 4 Fairness Matrix Runner

**Files:**
- Create: `scripts/run-phase4-fairness-matrix.ps1`

- [ ] **Step 1: Create the Phase 4 runner from the Phase 3 runner**

Create `scripts/run-phase4-fairness-matrix.ps1` by copying the structure of `scripts/run-phase3-matrix.ps1`, then apply these parameter defaults:

```powershell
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
```

Use output prefixes:

```powershell
$prefix = "$DateStamp-$runtimeName-phase4-$Dataset-$Scenario-vu-$vus-run-$run"
$warmupK6Path = Join-Path $rawOutputDir "$prefix-warmup-k6.json"
$measuredK6Path = Join-Path $rawOutputDir "$prefix-k6.json"
$metadataPath = Join-Path $rawOutputDir "$prefix-metadata.json"
$postgresResetPath = Join-Path $rawOutputDir "$prefix-postgres-reset.txt"
$postgresStatsPath = Join-Path $rawOutputDir "$prefix-postgres-stats.txt"
```

Runtime logs should use:

```powershell
$runtimePrefix = "$DateStamp-$runtimeName-phase4-$Dataset-$Scenario"
```

- [ ] **Step 2: Add preflight and environment capture**

Before launching the matrix, run:

```powershell
if (!$SkipJdkPreflight -and ($Runtime -eq "all" -or $Runtime -eq "payara-micro")) {
  & "$PSScriptRoot\test-phase4-jdk-preflight.ps1" `
    -DateStamp $DateStamp `
    -Dataset $Dataset `
    -Scenario $Scenario `
    -JvmArgs $JvmArgs `
    -Force:$Force
  if ($LASTEXITCODE -ne 0) {
    throw "Phase 4 JDK preflight failed."
  }
}

$environment = & "$PSScriptRoot\get-phase4-environment.ps1" `
  -JvmArgs $JvmArgs `
  -DbPoolMax $DbPoolMax `
  -DbPoolMinIdle $DbPoolMinIdle `
  -DbConnectionTimeoutMs $DbConnectionTimeoutMs `
  -DbIdleTimeoutMs $DbIdleTimeoutMs `
  -DbMaxLifetimeMs $DbMaxLifetimeMs |
  ConvertFrom-Json
```

- [ ] **Step 3: Add warmup then measured run sequence**

Inside each runtime/VU/run tuple:

```powershell
Invoke-Native -FilePath (Join-Path $PSScriptRoot "init-db.ps1") -ArgumentList @("-Dataset", $Dataset)
Invoke-WarmUpRequest -RuntimeName $runtimeName -Port $port

$warmupArgs = @(
  "-Scenario", $Scenario,
  "-BaseUrl", $baseUrl,
  "-SummaryPath", $tempPaths.warmupK6,
  "-OperationsLimit", "$OperationsLimit",
  "-Vus", "$vus",
  "-Duration", $WarmupDuration
)
if ($UseDockerK6) {
  $warmupArgs += "-UseDocker"
}

$warmupStartedAt = (Get-Date).ToUniversalTime().ToString("o")
Invoke-Native -FilePath (Join-Path $PSScriptRoot "run-k6.ps1") -ArgumentList $warmupArgs
$warmupFinishedAt = (Get-Date).ToUniversalTime().ToString("o")

Invoke-Native -FilePath (Join-Path $PSScriptRoot "capture-postgres-stats.ps1") -ArgumentList @(
  "-OutputPath", $tempPaths.postgresReset,
  "-Reset",
  "-Strict"
)

$rssBefore = (& "$PSScriptRoot\capture-runtime-rss.ps1" -RootProcessId $runtimeProcess.Id -Runtime $runtimeName -Port $port) | ConvertFrom-Json

$measuredArgs = @(
  "-Scenario", $Scenario,
  "-BaseUrl", $baseUrl,
  "-SummaryPath", $tempPaths.k6,
  "-OperationsLimit", "$OperationsLimit",
  "-Vus", "$vus",
  "-Duration", $Duration
)
if ($UseDockerK6) {
  $measuredArgs += "-UseDocker"
}

$k6StartedAt = (Get-Date).ToUniversalTime().ToString("o")
Invoke-Native -FilePath (Join-Path $PSScriptRoot "run-k6.ps1") -ArgumentList $measuredArgs
$k6FinishedAt = (Get-Date).ToUniversalTime().ToString("o")
```

Then capture RSS after, PostgreSQL stats, and metadata as in Phase 3.

- [ ] **Step 4: Add Phase 4 metadata fields**

Metadata must include:

```powershell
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
  jvmArgs = $runtimeJvmArgs
  poolSettings = [pscustomobject]@{
    maximumPoolSize = $DbPoolMax
    minimumIdle = $DbPoolMinIdle
    connectionTimeoutMs = $DbConnectionTimeoutMs
    idleTimeoutMs = $DbIdleTimeoutMs
    maxLifetimeMs = $DbMaxLifetimeMs
  }
  environment = $environment
  warmupK6Path = ConvertTo-RelativePath $warmupK6Path
  k6Path = ConvertTo-RelativePath $measuredK6Path
  postgresResetPath = ConvertTo-RelativePath $postgresResetPath
  postgresStatsPath = ConvertTo-RelativePath $postgresStatsPath
  gcLogPath = ConvertTo-RelativePath $gcLogPath
  runtimeStdoutPath = ConvertTo-RelativePath $runtimeOutPath
  runtimeStderrPath = ConvertTo-RelativePath $runtimeErrPath
  warmupStartedAt = $warmupStartedAt
  warmupFinishedAt = $warmupFinishedAt
  k6StartedAt = $k6StartedAt
  k6FinishedAt = $k6FinishedAt
  rssBefore = $rssBefore
  rssAfter = $rssAfter
  measuredAt = (Get-Date).ToUniversalTime().ToString("o")
}
```

- [ ] **Step 5: Verify script parses**

Run:

```powershell
Get-Command .\scripts\run-phase4-fairness-matrix.ps1
powershell -NoProfile -Command "$null = [System.Management.Automation.Language.Parser]::ParseFile('scripts\run-phase4-fairness-matrix.ps1', [ref]$null, [ref]$null); 'parse ok'"
```

Expected:

- Script resolves.
- Parser command prints `parse ok`.

- [ ] **Step 6: Commit Task 3**

Run:

```powershell
git add scripts/run-phase4-fairness-matrix.ps1
git commit -m "feat: add phase 4 fairness matrix runner"
```

## Task 4: Phase 4 Summary Support

**Files:**
- Modify: `scripts/summarize-phase3-results.ps1`

- [ ] **Step 1: Add Phase 4-friendly parameters**

Change the parameter block to:

```powershell
param(
  [string]$Pattern = "shared\report\raw\2026-05-22-*-large-realistic-operational-day-vu-*-run-*-metadata.json",
  [switch]$AsMarkdown,
  [switch]$IncludeWarmup
)
```

Do not change the default Pattern. Phase 3 summaries must remain unchanged.

- [ ] **Step 2: Validate Phase 4 warmup path when present**

Inside the `$records` loop, after `k6Path`, add:

```powershell
$warmupK6Path = $null
if ($null -ne $metadata.PSObject.Properties["warmupK6Path"]) {
  $warmupK6Path = Resolve-RepoPath (Get-RequiredString -Object $metadata -FieldPath "warmupK6Path" -SourcePath $file.FullName)
  if (!(Test-Path -LiteralPath $warmupK6Path)) {
    throw "Metadata references missing warmup k6 file '$warmupK6Path' from '$($file.FullName)'."
  }
}
```

Do not include warmup metrics in ranking rows unless `-IncludeWarmup` is explicitly passed.

- [ ] **Step 3: Add phase and duration columns if present**

Add these fields to each record:

```powershell
phase = if ($null -ne $metadata.PSObject.Properties["phase"]) { [string]$metadata.phase } else { "phase3" }
duration = if ($null -ne $metadata.PSObject.Properties["duration"]) { [string]$metadata.duration } else { "" }
warmupDuration = if ($null -ne $metadata.PSObject.Properties["warmupDuration"]) { [string]$metadata.warmupDuration } else { "" }
```

Add matching fields to `$rows`:

```powershell
phase = $first.phase
duration = $first.duration
warmupDuration = $first.warmupDuration
```

Keep existing output columns first. Append `phase`, `duration`, and `warmupDuration` at the end so existing Phase 3 table usage does not break.

- [ ] **Step 4: Verify Phase 3 output still works**

Run:

```powershell
.\scripts\summarize-phase3-results.ps1 -AsMarkdown
.\scripts\summarize-phase3-results.ps1 -Pattern "shared\report\raw\does-not-match-*.json"
```

Expected:

- First command prints 12 Phase 3 rows.
- Second command fails because an explicit pattern matched nothing.

- [ ] **Step 5: Commit Task 4**

Run:

```powershell
git add scripts/summarize-phase3-results.ps1
git commit -m "feat: support phase 4 benchmark summaries"
```

## Task 5: Phase 4 Smoke Run

**Files:**
- Add raw files under `shared/report/raw/`

- [ ] **Step 1: Prepare packaged runtimes**

Run:

```powershell
.\scripts\prepare-runtimes.ps1
```

Expected:

- Maven packages all runtimes and downloads GlassFish/Payara artifacts.

- [ ] **Step 2: Run one short smoke with preflight disabled only if current JDK is blocked**

Preferred command:

```powershell
.\scripts\run-phase4-fairness-matrix.ps1 -Runtime spring-boot -VuLevels 25 -Runs 1 -WarmupDuration 10s -Duration 20s -UseDockerK6 -Force
```

If Payara JDK preflight is already passing and time allows, also run:

```powershell
.\scripts\run-phase4-fairness-matrix.ps1 -Runtime payara-micro -VuLevels 25 -Runs 1 -WarmupDuration 10s -Duration 20s -UseDockerK6 -Force
```

Expected for each smoke:

- warmup k6 JSON exists;
- measured k6 JSON exists;
- metadata JSON exists;
- PostgreSQL reset and stats exist;
- metadata has `phase: "phase4"`;
- metadata has relative paths only;
- measured k6 has `metrics.checks.fails = 0`.

- [ ] **Step 3: Summarize smoke output**

Run:

```powershell
.\scripts\summarize-phase3-results.ps1 -Pattern "shared\report\raw\2026-05-22-*-phase4-large-realistic-operational-day-vu-25-run-1-metadata.json" -AsMarkdown
```

Expected:

- One row per runtime smoke completed.

- [ ] **Step 4: Commit smoke evidence**

Run:

```powershell
git add shared/report/raw/2026-05-22-*-phase4-large-realistic-operational-day-*
git commit -m "test: record phase 4 smoke benchmark"
```

## Task 6: Full Phase 4 Local Matrix

**Files:**
- Add raw files under `shared/report/raw/`

- [ ] **Step 1: Resolve JDK preflight before full run**

Run:

```powershell
.\scripts\test-phase4-jdk-preflight.ps1 -Force
```

Expected:

- Exit 0.
- Metadata has `unsupportedJdkDetected: false`.

If this fails because Payara reports unsupported JDK, stop and switch the shell/session to a Payara-supported JDK before continuing. Do not run the full Phase 4 matrix with `-SkipJdkPreflight`.

- [ ] **Step 2: Run required matrix**

Run:

```powershell
.\scripts\run-phase4-fairness-matrix.ps1 -Runtime all -VuLevels 25,100 -Runs 3 -WarmupDuration 60s -Duration 180s -UseDockerK6 -Force
```

Expected:

- 18 measured k6 JSON files.
- 18 warmup k6 JSON files.
- 18 metadata JSON files.
- 18 PostgreSQL reset files.
- 18 PostgreSQL stats files.
- Runtime GC/stdout/stderr logs for all runtimes.
- All measured runs have zero check failures, or the failed run is treated as a benchmark result and documented.

- [ ] **Step 3: Summarize full Phase 4 matrix**

Run:

```powershell
.\scripts\summarize-phase3-results.ps1 -Pattern "shared\report\raw\2026-05-22-*-phase4-large-realistic-operational-day-vu-*-run-*-metadata.json" -AsMarkdown
```

Expected:

- 6 rows: 3 runtimes x 2 VU levels.

- [ ] **Step 4: Commit full Phase 4 evidence**

Run:

```powershell
git add shared/report/raw/2026-05-22-*-phase4-large-realistic-operational-day-*
git commit -m "test: record phase 4 fairness benchmark"
```

## Task 7: Phase 4 Report Update

**Files:**
- Modify: `shared/report/2026-05-runtime-lab-report.md`

- [ ] **Step 1: Add Phase 4 section after Phase 3**

Add:

```markdown
## 5.3 Phase 4 Local Fairness Run

Phase 4 is the recommended local basis for the article. It keeps the Phase 3 application and workload, then tightens fairness controls: same supported JDK for all runtimes, fixed JVM budget, explicit pool settings, separated warmup, longer measured windows, and the same PostgreSQL attribution.
```

- [ ] **Step 2: Add Phase 4 table**

Populate the table from:

```powershell
.\scripts\summarize-phase3-results.ps1 -Pattern "shared\report\raw\2026-05-22-*-phase4-large-realistic-operational-day-vu-*-run-*-metadata.json" -AsMarkdown
```

Report table columns should be:

```markdown
| Runtime | VUs | Runs | Median p50 | Median p95 | Median p99 | Median throughput | Worst error rate | Check failures | Median RSS before | Median RSS after |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
```

- [ ] **Step 3: Add interpretation**

Write a concise interpretation:

- 25 VU = normal operational load.
- 100 VU = pressure load and main comparison.
- Explain whether Phase 4 confirms or changes Phase 3.
- Distinguish fixed JVM budget from Phase 3 default RSS.
- Mention any remaining stderr warnings.
- State that external replication remains Phase 5.

- [ ] **Step 4: Update Decision Matrix and Limitations**

Update `## 8. Decision Matrix` only if Phase 4 changes the recommendation.

Update `## 9. Limitations`:

```markdown
- Phase 4 improves local fairness with same-JDK execution, separated warmup, longer measured windows, fixed JVM budget, and explicit pool settings. It still runs on one workstation; external replication is Phase 5.
```

- [ ] **Step 5: Commit report**

Run:

```powershell
git diff --check
git add shared/report/2026-05-runtime-lab-report.md
git commit -m "docs: report phase 4 local fairness benchmark"
```

## Task 8: Final Verification and Review

**Files:**
- No planned edits unless review finds issues.

- [ ] **Step 1: Run tests**

Run:

```powershell
mvn -q test
```

Expected:

- Exit 0.

- [ ] **Step 2: Verify k6 scenario**

Run:

```powershell
docker run --rm -i -v ${PWD}:/work -w /work grafana/k6 inspect shared/benchmark/k6/realistic-operational-day.js
```

Expected:

- Output includes:

```json
"checks": [
  "rate==1"
]
```

- [ ] **Step 3: Verify Phase 3 and Phase 4 summaries**

Run:

```powershell
.\scripts\summarize-phase3-results.ps1 -AsMarkdown
.\scripts\summarize-phase3-results.ps1 -Pattern "shared\report\raw\2026-05-22-*-phase4-large-realistic-operational-day-vu-*-run-*-metadata.json" -AsMarkdown
```

Expected:

- Phase 3 still emits 12 rows.
- Phase 4 emits 6 rows after the full matrix exists.

- [ ] **Step 4: Verify evidence paths**

Run a PowerShell metadata validator:

```powershell
$root = (Get-Location).Path
$files = Get-ChildItem shared\report\raw\2026-05-22-*-phase4-large-realistic-operational-day-vu-*-run-*-metadata.json
foreach ($file in $files) {
  $metadata = Get-Content -Raw $file.FullName | ConvertFrom-Json
  foreach ($field in @("warmupK6Path", "k6Path", "postgresResetPath", "postgresStatsPath", "gcLogPath", "runtimeStdoutPath", "runtimeStderrPath")) {
    $value = [string]$metadata.$field
    if ([System.IO.Path]::IsPathRooted($value)) {
      throw "$($file.Name) has absolute path in $field"
    }
    $fullPath = Join-Path $root ($value -replace "/", "\")
    if (!(Test-Path -LiteralPath $fullPath)) {
      throw "$($file.Name) references missing $field at $value"
    }
  }
}
"phase4 metadata paths ok"
```

Expected:

- Prints `phase4 metadata paths ok`.

- [ ] **Step 5: Request final code review**

Dispatch a review over:

```powershell
git diff 64c43a2..HEAD
```

Reviewer focus:

- Phase 4 does not mutate app behavior.
- Preflight fails when Payara reports unsupported JDK.
- Warmup is not included in ranking metrics.
- Postgres stats reset happens after warmup and before measurement.
- Metadata links all evidence with relative paths.
- Report avoids production/universal claims.

- [ ] **Step 6: Final status**

Run:

```powershell
git status --short
git log --oneline -10
```

Expected:

- Clean worktree.
- Recent Phase 4 commits visible.

## Self-Review

- Spec coverage: JDK baseline, warmup, duration, JVM flags, pool settings, PostgreSQL metadata, evidence files, reporting, and Phase 5 boundary are covered.
- Red-flag scan: no incomplete markers or ambiguous underspecified steps remain.
- Scope check: external replication is not implemented in this plan.
- Type consistency: Phase 4 metadata uses `phase`, `warmupDuration`, `warmupK6Path`, `k6Path`, `poolSettings`, and `environment` consistently.
