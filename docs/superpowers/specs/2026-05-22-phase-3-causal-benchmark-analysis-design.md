# Phase 3 Causal Benchmark Analysis Design

## Purpose

Phase 2 produced a serious read/write benchmark: Spring Boot, Embedded GlassFish, and Payara Micro ran the same PostgreSQL-backed application, same API contract, same `large` dataset, and same `realistic-operational-day` workload. Embedded GlassFish had the strongest median p95 and throughput in that workstation run.

Phase 3 answers the next question:

> Why did the runtimes behave that way, and does the ranking hold when pressure increases?

This phase must not add new application features or change endpoint behavior. The benchmark target stays stable so the new data explains Phase 2 instead of moving the goalposts.

## Non-Goals

- No new business endpoints.
- No schema changes beyond PostgreSQL observability configuration.
- No production tuning contest.
- No claims that one runtime is universally faster.
- No fabricated memory, GC, or database data for already completed Phase 2 runs.

## Benchmark Matrix

Each runtime will run the same scenario and dataset:

- Runtimes:
  - `spring-boot` on port `18080`
  - `embedded-glassfish` on port `18081`
  - `payara-micro` on port `18082`
- Dataset: `large`
- Scenario: `realistic-operational-day`
- VUs: `10`, `25`, `50`, `100`
- Repetitions: `3` per runtime/VU pair

That produces 36 measured k6 runs:

```text
3 runtimes * 4 VU levels * 3 repetitions = 36 runs
```

The runner must make overwrite behavior explicit. Existing raw files are never overwritten unless the caller passes an intentional force option.

## Evidence Captured Per Run

Every measured run must produce a small evidence bundle:

- k6 summary JSON.
- runtime metadata JSON.
- Java RSS sample before and after k6.
- GC log file for the packaged runtime process.
- PostgreSQL `pg_stat_statements` top query snapshot after the run.
- optional runner console log if the runtime fails or k6 exits non-zero.

File names should include date, runtime, dataset, scenario, VU count, and run number:

```text
shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-vu-25-run-2-k6.json
shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-vu-25-run-2-metadata.json
shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-vu-25-run-2-postgres-stats.txt
shared/report/raw/2026-05-22-spring-boot-large-realistic-operational-day-vu-25-run-2-gc.log
```

## PostgreSQL Observability

The Docker PostgreSQL setup should enable `pg_stat_statements` through stable container startup configuration, not by relying on manual interactive changes.

Requirements:

- `shared_preload_libraries=pg_stat_statements` is active for the benchmark container.
- The `shipments` database creates the extension during initialization.
- The runner resets stats before each measured run.
- The stats capture includes at least:
  - query text, normalized by PostgreSQL.
  - call count.
  - total execution time.
  - mean execution time.
  - rows returned/affected.

If enabling the extension fails in the local Docker environment, the run must stop before recording benchmark results. Phase 3 depends on DB attribution.

## Runtime Observability

Packaged runtime startup should accept optional JVM arguments so the runner can add GC logging without modifying application code.

GC logs should use a consistent filename per run. The exact JVM flag may be:

```text
-Xlog:gc*:file=<path>:time,uptime,level,tags
```

RSS capture should sample the Java process associated with the packaged runtime. At minimum:

- RSS before k6 starts.
- RSS after k6 completes.
- process id.
- runtime name.
- port.

Future phases may add periodic RSS sampling, but Phase 3 only requires before/after samples.

## Runner Design

The existing `scripts/run-packaged-app.ps1`, `scripts/run-k6.ps1`, and `scripts/run-runtime-k6-repetitions.ps1` should remain usable.

Phase 3 should add a higher-level matrix runner instead of overloading the Phase 2 repetition script:

```text
scripts/run-phase3-matrix.ps1
```

Responsibilities:

1. Build or verify packaged artifacts are available.
2. For each runtime:
   - start packaged runtime with GC logging enabled.
   - wait for `/ready`.
   - for each VU level and repetition:
     - reset DB to `large`.
     - reset `pg_stat_statements`.
     - capture RSS before.
     - run k6 with `VUS=<value>`.
     - capture RSS after.
     - capture PostgreSQL stats.
     - write metadata.
   - stop runtime process tree.
3. Fail fast when a run fails, leaving raw evidence for diagnosis.

The runner should support running a subset:

```powershell
.\scripts\run-phase3-matrix.ps1 -Runtime spring-boot -VuLevels 10,25 -Runs 1
```

That keeps iteration practical before executing the full matrix.

## Summarization

The current `scripts/summarize-k6-results.ps1` is useful but too narrow for Phase 3. Add a separate summarizer:

```text
scripts/summarize-phase3-results.ps1
```

It should read Phase 3 raw files and produce a table grouped by runtime and VUs:

- median p50.
- median p95.
- median p99.
- median throughput.
- worst error rate.
- total check failures.
- median RSS before.
- median RSS after.
- top PostgreSQL query by total time.

GC summarization can start modestly:

- count GC log lines.
- extract the largest pause duration if visible in the JDK log format.

If GC parsing is too brittle, the report should link the raw GC logs and avoid overclaiming.

## Reporting

Update `shared/report/2026-05-runtime-lab-report.md` with a new section:

```text
Phase 3 Causal Analysis
```

The section should separate facts from interpretation:

- What changed from Phase 2 methodology.
- Load matrix results.
- DB query attribution.
- RSS behavior.
- GC observations.
- Whether the Phase 2 ranking held under higher VUs.
- Recommendation changes, if any.

The report must preserve the Phase 2 conclusion as historical evidence and add Phase 3 as a deeper follow-up, not rewrite old results.

## Acceptance Criteria

- `mvn test` passes before and after implementation.
- PostgreSQL starts with `pg_stat_statements` available.
- The runner can execute a one-runtime smoke matrix with `-Runs 1 -VuLevels 10`.
- The full matrix can run without overwriting previous raw files unless forced.
- k6 exits non-zero if any check fails.
- Each measured run writes k6 JSON, metadata JSON, PostgreSQL stats, and GC log paths.
- The summarizer emits grouped runtime/VU results from raw files.
- The report states limitations clearly and does not claim universal runtime superiority.

## Expected Interpretation Boundary

Phase 3 may support statements like:

> In this workstation matrix, Embedded GlassFish kept lower p95 through 50 VUs, while Spring Boot showed higher tail latency correlated with query time and GC/RSS behavior.

Phase 3 must not support statements like:

> Embedded GlassFish is faster than Spring Boot in production.

Production claims would require production-grade tuning, multiple machines, longer runs, independent reproducibility, and environment-level telemetry outside this lab.
