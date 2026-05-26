# Enterprise Runtime Lab Report - May 2026

## 1. Question

In which operational situations is Embedded GlassFish a good decision compared with Spring Boot and Payara Micro for a modern Java enterprise API?

## 2. Compared Scope

Phase 1 compares:

- Spring Boot
- Embedded GlassFish
- Payara Micro

The shared application is `shipment-intelligence`: tracking reads, event ingestion, operational summaries, PostgreSQL persistence, health/readiness, and benchmark scripts.

Methodological spoiler for the article: the comparison did not end where the early runs suggested. Phase 2 and Phase 3 made Embedded GlassFish look especially strong and forced a more serious Jakarta EE evaluation. Phase 4 then tightened the methodology with one supported JDK, separated warmup, longer measured windows, fixed JVM budget, explicit pool settings, and stronger DB attribution. Under that fairer local run, Spring Boot produced the best median latency/throughput profile for this workload. That does not invalidate GlassFish or Payara; it changes the story into a more useful one: modern Jakarta EE is viable, but Spring Boot remains the pragmatic greenfield default for this team unless there is a deliberate Jakarta EE reason.

For Jakarta EE readers: this was not an attempt to judge Jakarta EE as nostalgia or legacy. Embedded GlassFish and Payara Micro implemented the same functional contract as Spring Boot: endpoints, PostgreSQL persistence, event writes, health/readiness, pooling, packaging, and container execution. The friction we felt was mostly around learning, wiring, packaging, logs, datasource configuration, and runtime interpretation, not around the Jakarta APIs themselves.

## 3. Methodology

Every runtime must use:

- the same PostgreSQL schema;
- the same seed dataset;
- the same HTTP contract;
- the same k6 scenarios;
- documented build and run commands.

Results are invalid if a runtime implements a different behavior for the measured endpoint.

This is not a pure runtime benchmark. The measured path includes HTTP handling, JSON serialization, JDBC access, connection pooling, PostgreSQL aggregation work, Dockerized k6, and the host machine. Phase 4 is the fairest local comparison in this lab, but not a universal production ranking.

Startup measurement uses `scripts/prepare-runtimes.ps1` once, then `scripts/measure-runtime.ps1 -Packaged` to launch the prebuilt artifact, poll `/ready`, capture Java RSS, and stop the process tree. The `readyAfterMs` value is elapsed time from packaged process launch to HTTP 200.

## 4. Environment

Record before each run:

- OS:
- CPU:
- RAM:
- Java version:
- Docker version:
- PostgreSQL image:
- Runtime version:
- Dataset:
- Profile:

Current run, 2026-05-20:

- OS: Microsoft Windows 11 Pro 10.0.26100, 64-bit
- CPU: Intel Core i5-9400F, 6 cores / 6 logical processors
- Java used by Maven/runtime scripts: Eclipse Temurin 25.0.2
- Docker: 29.4.0
- PostgreSQL image: `postgres:16-alpine`
- Datasets: `small`, 3 shipments; `medium`, 10,000 shipments; `large`, 100,000 shipments seed validated
- k6 runner: Docker image `grafana/k6`
- Execution shape: one runtime active at a time for recorded rows

Additional run, 2026-05-21:

- Dataset: `large`, 100,000 shipments
- Scenario: `bounded-operational-day`
- Operational query window: `/operations/delayed-shipments?limit=100&offset=0`
- Execution shape: packaged runtimes, one runtime active at a time, Dockerized k6

Additional run, 2026-05-22:

- Dataset: `large`, 100,000 shipments
- Scenario: `realistic-operational-day`
- VU matrix: 10, 25, 50, and 100 VUs
- Runs: 3 per runtime/VU pair, 36 measured runs total
- Duration: 30 seconds per measured run
- Attribution: `pg_stat_statements` reset per run, before/after RSS sampling, runtime stdout/stderr, and JVM GC logs
- Runtime JVM observed in Phase 3 logs: Java 22.0.2
- PostgreSQL container: `pg_stat_statements` preloaded, `/dev/shm` increased to 512 MB after an initial 50 VU run exposed PostgreSQL shared-memory exhaustion
- Execution shape: packaged runtimes, one runtime active at a time, Dockerized k6

Additional Phase 4 run, 2026-05-22:

- Dataset: `large`, 100,000 shipments
- Scenario: `realistic-operational-day`
- VU matrix: 25 and 100 VUs
- Runs: 3 per runtime/VU pair, 18 measured runs total
- Warmup: 60 seconds per runtime/VU/run tuple, not included in ranking metrics
- Duration: 180 seconds per measured run
- JVM: Eclipse Temurin 21.0.10 for all runtimes
- JVM budget: `-Xms512m -Xmx512m`
- DB pool settings: explicit Phase 4 metadata captured for all runtimes. Jakarta runtimes were launched with max 20, min idle 5, connection timeout 30s, idle timeout 600s, max lifetime 1800s. Spring Boot kept its application-configured Hikari pool.
- Attribution: `pg_stat_statements` reset after warmup and before measurement, before/after RSS, runtime stdout/stderr, and JVM GC logs
- Execution shape: packaged runtimes, one runtime active at a time, Dockerized k6
- Harness update after reviewer feedback: future Phase 4 runs also preserve full k6 console output beside each k6 summary JSON. The already-recorded 2026-05-22 Phase 4 matrix preserved k6 summary JSON and metadata, but not complete k6 console stdout/stderr.

## 5. Raw Results

| Runtime | Dataset | Scenario | p50 | p95 | p99 | Throughput | Error rate | RSS | Notes |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| Spring Boot | small | read-tracking | 5.33 ms | 26.82 ms | 64.89 ms | 89.36 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-spring-boot-read-tracking.json` |
| Embedded GlassFish | small | read-tracking | 6.34 ms | 33.45 ms | 70.92 ms | 85.50 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-embedded-glassfish-read-tracking.json` |
| Payara Micro | small | read-tracking | 4.45 ms | 15.42 ms | 61.64 ms | 92.40 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-payara-micro-read-tracking.json` |
| Spring Boot | small | mixed-operational-day | 4.89 ms | 20.58 ms | 65.20 ms | 91.59 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-spring-boot-mixed-operational-day.json` |
| Embedded GlassFish | small | mixed-operational-day | 6.43 ms | 69.20 ms | 247.91 ms | 83.33 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-embedded-glassfish-mixed-operational-day.json` |
| Payara Micro | small | mixed-operational-day | 3.59 ms | 10.80 ms | 26.64 ms | 94.59 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-payara-micro-mixed-operational-day.json` |
| Spring Boot | medium | read-tracking | 4.88 ms | 22.60 ms | 102.03 ms | 89.61 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-spring-boot-medium-read-tracking.json` |
| Embedded GlassFish | medium | read-tracking | 5.25 ms | 18.87 ms | 63.28 ms | 88.57 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-embedded-glassfish-medium-read-tracking.json` |
| Payara Micro | medium | read-tracking | 5.54 ms | 27.04 ms | 76.57 ms | 86.85 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-payara-micro-medium-read-tracking.json` |
| Spring Boot | medium | mixed-operational-day | 4.61 ms | 36.55 ms | 133.59 ms | 88.88 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-spring-boot-medium-mixed-operational-day.json` |
| Embedded GlassFish | medium | mixed-operational-day | 4.57 ms | 34.17 ms | 82.24 ms | 90.10 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-embedded-glassfish-medium-mixed-operational-day.json` |
| Payara Micro | medium | mixed-operational-day | 4.96 ms | 34.85 ms | 74.07 ms | 89.93 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-payara-micro-medium-mixed-operational-day.json` |
| Spring Boot | large | bounded-operational-day | 8.07 ms | 38.06 ms | 88.09 ms | 84.66 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-21-spring-boot-large-bounded-operational-day.json` |
| Embedded GlassFish | large | bounded-operational-day | 7.00 ms | 34.55 ms | 82.46 ms | 83.14 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-21-embedded-glassfish-large-bounded-operational-day.json` |
| Payara Micro | large | bounded-operational-day | 11.24 ms | 50.39 ms | 93.59 ms | 78.96 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-21-payara-micro-large-bounded-operational-day.json` |

The recorded rows were rerun after adding explicit `summaryTrendStats` to the k6 scenarios so p99 is preserved in raw JSON.
The `bounded-operational-day` scenario exists because the large dataset can contain many delayed shipments. It keeps the endpoint behavior realistic by using the paginated contract instead of transferring every delayed row on each operational request.

## 5.1 Phase 2 Realistic Operational Benchmark

Scenario: `realistic-operational-day`

Traffic mix:

- 70% tracking reads
- 10% delayed shipments, bounded to 100 rows
- 5% route delay summary
- 5% customer volume summary
- 10% event ingestion writes

Each runtime was measured with three large-dataset runs. Ranking is based on median behavior across runs, not a single run. Before measurement, each packaged runtime passed a smoke `POST /shipments/TRK-00000001/events` request returning `202 Accepted`.

Individual Phase 2 runs:

| Runtime | Run | p50 | p95 | p99 | Throughput | Error rate | Check failures | Raw |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| Spring Boot | 1 | 21.39 ms | 130.74 ms | 223.02 ms | 71.37 req/s | 0.00% | 0 | `shared/report/raw/2026-05-21-spring-boot-large-realistic-operational-day-run-1.json` |
| Spring Boot | 2 | 51.43 ms | 359.03 ms | 594.74 ms | 49.36 req/s | 0.00% | 0 | `shared/report/raw/2026-05-21-spring-boot-large-realistic-operational-day-run-2.json` |
| Spring Boot | 3 | 36.59 ms | 340.50 ms | 787.75 ms | 53.36 req/s | 0.00% | 0 | `shared/report/raw/2026-05-21-spring-boot-large-realistic-operational-day-run-3.json` |
| Embedded GlassFish | 1 | 4.66 ms | 55.13 ms | 70.42 ms | 88.10 req/s | 0.00% | 0 | `shared/report/raw/2026-05-21-embedded-glassfish-large-realistic-operational-day-run-1.json` |
| Embedded GlassFish | 2 | 4.47 ms | 58.77 ms | 111.85 ms | 86.46 req/s | 0.00% | 0 | `shared/report/raw/2026-05-21-embedded-glassfish-large-realistic-operational-day-run-2.json` |
| Embedded GlassFish | 3 | 6.96 ms | 84.42 ms | 184.49 ms | 80.93 req/s | 0.00% | 0 | `shared/report/raw/2026-05-21-embedded-glassfish-large-realistic-operational-day-run-3.json` |
| Payara Micro | 1 | 20.45 ms | 139.42 ms | 238.61 ms | 70.91 req/s | 0.00% | 0 | `shared/report/raw/2026-05-21-payara-micro-large-realistic-operational-day-run-1.json` |
| Payara Micro | 2 | 16.32 ms | 135.76 ms | 294.72 ms | 71.17 req/s | 0.00% | 0 | `shared/report/raw/2026-05-21-payara-micro-large-realistic-operational-day-run-2.json` |
| Payara Micro | 3 | 11.79 ms | 110.31 ms | 184.52 ms | 75.61 req/s | 0.00% | 0 | `shared/report/raw/2026-05-21-payara-micro-large-realistic-operational-day-run-3.json` |

Aggregate Phase 2 results:

| Runtime | Median p50 | Median p95 | Median p99 | Median throughput | Worst error rate |
|---|---:|---:|---:|---:|---:|
| Embedded GlassFish | 4.66 ms | 58.77 ms | 111.85 ms | 86.46 req/s | 0.00% |
| Payara Micro | 16.32 ms | 135.76 ms | 238.61 ms | 71.17 req/s | 0.00% |
| Spring Boot | 36.59 ms | 340.50 ms | 594.74 ms | 53.36 req/s | 0.00% |

In this workstation run, Embedded GlassFish had the strongest median latency and throughput in the realistic write/read mix. Payara Micro was second. Spring Boot showed higher variance and slower median p95/p99 in this specific Phase 2 scenario. This is evidence for the lab configuration, not a universal runtime ranking.

`pg_stat_statements` was not enabled in the PostgreSQL container, so query-level DB attribution was not captured. Raw notes are stored at:

- `shared/report/raw/2026-05-21-spring-boot-large-realistic-operational-day-postgres-stats.txt`
- `shared/report/raw/2026-05-21-embedded-glassfish-large-realistic-operational-day-postgres-stats.txt`
- `shared/report/raw/2026-05-21-payara-micro-large-realistic-operational-day-postgres-stats.txt`

RSS was measured for packaged startup in section 6, but not captured per Phase 2 run. That remains a follow-up requirement before making memory-efficiency claims about the realistic workload.

## 5.2 Phase 3 Causal Analysis

Phase 3 keeps the Phase 2 application and `realistic-operational-day` scenario stable, then adds PostgreSQL query attribution, before/after RSS sampling, JVM GC logs, runtime stderr/stdout capture, and a VU matrix at 10, 25, 50, and 100 VUs.

The matrix produced 36 measured runs: 3 runtimes x 4 VU levels x 3 runs. All 36 runs completed with `0` k6 check failures and `0.00%` HTTP error rate. The values below come from this reproducible summary command, with display names and units added for the report:

```powershell
.\scripts\summarize-phase3-results.ps1 -AsMarkdown
```

| Runtime | VUs | Runs | Median p50 | Median p95 | Median p99 | Median throughput | Worst error rate | Check failures | Median RSS before | Median RSS after |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Embedded GlassFish | 10 | 3 | 3.30 ms | 46.74 ms | 61.26 ms | 90.68 req/s | 0.00% | 0 | 332.8 MB | 346.7 MB |
| Embedded GlassFish | 25 | 3 | 3.17 ms | 53.21 ms | 81.64 ms | 221.64 req/s | 0.00% | 0 | 354.2 MB | 355.6 MB |
| Embedded GlassFish | 50 | 3 | 17.86 ms | 97.39 ms | 154.89 ms | 376.01 req/s | 0.00% | 0 | 360.6 MB | 360.6 MB |
| Embedded GlassFish | 100 | 3 | 115.68 ms | 230.57 ms | 321.60 ms | 443.03 req/s | 0.00% | 0 | 360.3 MB | 360.5 MB |
| Payara Micro | 10 | 3 | 3.41 ms | 46.13 ms | 58.88 ms | 90.43 req/s | 0.00% | 0 | 424.2 MB | 438.8 MB |
| Payara Micro | 25 | 3 | 3.35 ms | 52.82 ms | 75.59 ms | 223.13 req/s | 0.00% | 0 | 447.4 MB | 447.8 MB |
| Payara Micro | 50 | 3 | 9.23 ms | 98.72 ms | 178.32 ms | 397.59 req/s | 0.00% | 0 | 449.3 MB | 449.7 MB |
| Payara Micro | 100 | 3 | 95.78 ms | 258.42 ms | 363.58 ms | 464.84 req/s | 0.00% | 0 | 451.8 MB | 452.7 MB |
| Spring Boot | 10 | 3 | 3.08 ms | 47.50 ms | 59.86 ms | 90.63 req/s | 0.00% | 0 | 221.7 MB | 251.0 MB |
| Spring Boot | 25 | 3 | 3.26 ms | 52.29 ms | 80.83 ms | 223.58 req/s | 0.00% | 0 | 255.7 MB | 256.1 MB |
| Spring Boot | 50 | 3 | 10.65 ms | 107.40 ms | 189.79 ms | 390.38 req/s | 0.00% | 0 | 261.4 MB | 261.8 MB |
| Spring Boot | 100 | 3 | 99.20 ms | 277.72 ms | 374.63 ms | 461.59 req/s | 0.00% | 0 | 264.6 MB | 264.7 MB |

The Phase 3 result is more nuanced than the Phase 2 headline. At 10 and 25 VUs, all three runtimes are effectively close for p95 and throughput. At 50 and 100 VUs, Embedded GlassFish keeps the lowest median p95/p99 in this workstation run. Payara Micro and Spring Boot show slightly higher median throughput at 100 VUs, but with worse tail latency. Spring Boot remains the lowest RSS runtime by a large margin.

### Database Attribution

`pg_stat_statements` was enabled for Phase 3 and reset before each measured run. The raw top-query snapshots are stored beside each k6 summary under `shared/report/raw/`.

The DB attribution points to the analytical aggregation endpoints as the dominant database cost, not tracking reads. At 100 VUs run 2, the route-delay summary query was the top query for all runtimes:

| Runtime | Calls | Total DB exec time | Mean DB exec time |
|---|---:|---:|---:|
| Embedded GlassFish | 648 | 55,488.67 ms | 85.63 ms |
| Payara Micro | 707 | 114,679.45 ms | 162.21 ms |
| Spring Boot | 691 | 116,075.25 ms | 167.98 ms |

The customer-volume aggregation was consistently the next major query. Tracking reads stayed cheap relative to those aggregations: in the same 100 VU run 2 samples, tracking reads averaged 0.18 ms for Embedded GlassFish, 0.33 ms for Payara Micro, and 0.31 ms for Spring Boot.

This supports a narrow causal reading: the high-VU tail latency is strongly influenced by shared PostgreSQL aggregation work. It does not prove that the runtime alone caused the difference; it shows that the runtime comparison is being made under a DB-heavy bottleneck that all three runtimes exercise through the same HTTP contract.

### Runtime Attribution

RSS was sampled before and after each k6 run. GC logs were captured per runtime process. These are local workstation observations, not production memory claims.

The RSS pattern is stable after warmup:

- Spring Boot: lowest median RSS, roughly 212-265 MB before each measured run.
- Embedded GlassFish: middle RSS, roughly 279-361 MB before each measured run.
- Payara Micro: highest RSS, roughly 422-452 MB before each measured run.

GC logging confirms all runtimes used Java 22.0.2 and the same JVM heap defaults on this machine: G1, 512 MB initial heap, and 8,176 MB max heap. No full GC was observed in the reviewed runtime logs.

Runtime stderr is not perfectly clean. Payara Micro reports that this Java version is unsupported and logs an SLF4J cache clearing `NullPointerException`. Embedded GlassFish logs `SEVERE: Error adding HttpProbes`. k6 still recorded zero HTTP errors and zero check failures, but these stderr entries matter for a fair article: they should be disclosed and followed up with a rerun on a vendor-supported JDK before making production-grade claims.

### Phase 3 Decision Read

- If the target question is operational tail latency under this DB-heavy realistic workload, Embedded GlassFish has the strongest Phase 3 evidence.
- If the target question is memory footprint and ecosystem default, Spring Boot remains strongest despite worse high-VU tail latency in this run.
- If the target question is maximum throughput at 100 VUs, Payara Micro slightly leads in this run, but it also has the highest RSS and noisier stderr under the current JDK.
- If the target question is "what should I use?", the answer is situational: the benchmark no longer supports a single global winner.

## 5.3 Phase 4 Local Fairness Run

Phase 4 is the recommended local basis for the article. It keeps the Phase 3 application and workload, then tightens fairness controls: same supported JDK for all runtimes, fixed JVM budget, explicit pool settings, separated warmup, longer measured windows, and the same PostgreSQL attribution.

The matrix produced 18 measured runs: 3 runtimes x 2 VU levels x 3 runs. The values below come from:

```powershell
.\scripts\summarize-phase3-results.ps1 -Pattern "shared\report\raw\2026-05-22-*-phase4-large-realistic-operational-day-vu-*-run-*-metadata.json" -AsMarkdown
```

| Runtime | VUs | Runs | Median p50 | Median p95 | Median p99 | Median throughput | Worst error rate | Check failures | Median RSS before | Median RSS after |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Embedded GlassFish | 25 | 3 | 38.03 ms | 198.83 ms | 371.96 ms | 151.26 req/s | 0.00% | 0 | 579.1 MB | 591.9 MB |
| Embedded GlassFish | 100 | 3 | 320.12 ms | 540.00 ms | 677.23 ms | 229.28 req/s | 0.01% | 5 | 593.9 MB | 594.2 MB |
| Payara Micro | 25 | 3 | 33.10 ms | 188.16 ms | 336.77 ms | 156.48 req/s | 0.00% | 0 | 694.3 MB | 696.7 MB |
| Payara Micro | 100 | 3 | 204.61 ms | 588.31 ms | 870.53 ms | 284.29 req/s | 0.00% | 0 | 715.7 MB | 716.7 MB |
| Spring Boot | 25 | 3 | 4.59 ms | 66.92 ms | 110.03 ms | 213.13 req/s | 0.01% | 2 | 517.5 MB | 521.8 MB |
| Spring Boot | 100 | 3 | 149.36 ms | 341.69 ms | 473.41 ms | 372.56 req/s | 0.04% | 25 | 543.0 MB | 551.2 MB |

25 VUs represents the normal operational load in this lab. Under that load, Spring Boot is clearly ahead on median latency and throughput. Payara Micro and Embedded GlassFish are close to each other, with Payara slightly ahead on p50, p95, p99, and throughput. Spring Boot also has lower RSS than both Jakarta runtimes, although the fixed heap budget makes Phase 4 memory comparisons less about JVM max heap and more about runtime/application overhead inside the same cap.

100 VUs is the pressure load and the main comparison point. Phase 4 changes the Phase 3 headline: Spring Boot now has the strongest median p95/p99 and throughput. Payara Micro is the strongest Jakarta EE result at 100 VUs by p50 and throughput, and it completed the measured runs with zero k6 check failures. Embedded GlassFish remains viable, but it no longer leads the tail-latency comparison once the supported JDK, fixed JVM budget, warmup, and longer windows are applied.

The check failures should not be hidden. They are preserved in the raw k6 summaries and metadata as benchmark results: Spring Boot had 2 grouped check failures at 25 VUs and 25 at 100 VUs; Embedded GlassFish had 5 at 100 VUs; Payara Micro had 0 measured check failures. During execution, k6 printed low-rate Docker `host.docker.internal` dial timeout messages, but those console lines were not preserved in the 2026-05-22 raw JSON artifacts. The preserved evidence is therefore the k6 failure counts and nonzero error-rate rows, not a proven root-cause attribution. The harness now preserves full k6 console output for future runs. This reinforces why external replication remains Phase 5.

Phase 4 also changes the operational-readiness caveat for Payara Micro. The Phase 3 unsupported-JDK warning is resolved in Phase 4: Payara preflight passed on Temurin 21 with `unsupportedJdkDetected: false`. Runtime stderr still is not completely clean across the app-server runtimes; the report keeps those logs as operational friction rather than ignoring them.

## 6. Startup and RSS

| Runtime | Ready after | RSS | Java processes | Notes |
|---|---:|---:|---:|---|
| Spring Boot | 9,813 ms | 203.0 MB | 1 | Raw: `shared/report/raw/2026-05-20-spring-boot-packaged-startup-rss.json` |
| Embedded GlassFish | 18,176 ms | 305.4 MB | 1 | Raw: `shared/report/raw/2026-05-20-embedded-glassfish-packaged-startup-rss.json` |
| Payara Micro | 31,831 ms | 335.2 MB | 1 | Raw: `shared/report/raw/2026-05-20-payara-micro-packaged-startup-rss.json` |

## 7. Implementation Friction

| Runtime | Build friction | DB config | Health/readiness | Logs | Metrics | Debugging notes |
|---|---|---|---|---|---|---|
| Spring Boot | Maven `spring-boot:run` works via `scripts/run-app.ps1`; packaged `java -jar` works via `scripts/run-packaged-app.ps1` | Spring datasource config in `application.yml` | `/ready` endpoint available | | | Needed explicit Spring Boot `repackage` execution before fair packaged startup measurements |
| Embedded GlassFish | WAR builds and runs with `glassfish-embedded-all:8.0.2` via `scripts/run-app.ps1` | JDBC repositories read PostgreSQL through an application-scoped HikariCP pool with system properties/env fallback | `/ready` endpoint available; startup probe polls it after caller starts runtime | | | Hikari needed explicit `org.postgresql.Driver` configuration inside Embedded GlassFish |
| Payara Micro | WAR builds and runs with `fish.payara.extras:payara-micro:7.2026.4` via `scripts/run-app.ps1` | JDBC repositories read PostgreSQL through an application-scoped HikariCP pool with system properties/env fallback | `/ready` endpoint available; startup probe polls it after caller starts runtime | | | CDI ambiguity appeared when both in-memory and JDBC repositories were beans; fixed by keeping in-memory repository test-only/manual |

## 8. Decision Matrix

| Situation | Recommended runtime | Reason |
|---|---|---|
| Ecosystem, hiring, memory footprint, and strongest Phase 4 local performance matter most | Spring Boot | Still the default choice when team familiarity, library ecosystem, and operational conventions dominate. In Phase 4 it also had the best median p95/p99 and throughput at 25 and 100 VUs, with lower RSS than both Jakarta runtimes. The caveat is that it recorded low-rate k6 check failures in this local run. |
| Jakarta EE standard API with embedded-server simplicity | Embedded GlassFish | Credible and serious enough for the article, especially because it implements the same DB-backed contract with real event writes and a lean embedded shape. Phase 4 is less favorable than Phase 3: it no longer leads tail latency and recorded 5 check failures at 100 VUs, so the recommendation should be situational rather than a performance win claim. |
| Jakarta EE micro runtime with cleaner Phase 4 pressure-run correctness | Payara Micro | Strongest Jakarta EE result in Phase 4 at 100 VUs by p50 and throughput, and the only runtime with zero measured check failures at both 25 and 100 VUs. It still has the highest RSS, but the unsupported-JDK caveat from Phase 3 is resolved by the supported-JDK preflight. |

## 9. Situational Decision Guide

This is the practical decision guide I would use after the lab. It combines measured behavior, development experience, operational friction, and team context. It should not be read as a universal ranking.

| Situation | What I would choose | Why |
|---|---|---|
| New product, small team, no existing Jakarta EE investment | Spring Boot | It has the lowest adoption friction for this team, the strongest ecosystem defaults, the easiest hiring/onboarding story, and the strongest Phase 4 local performance profile. |
| New internal API where the team already knows Spring | Spring Boot | The productivity advantage is real. The team can spend less time on runtime mechanics and more time on domain behavior, observability, delivery, and database design. |
| New project where the organization wants Jakarta EE standards deliberately | Embedded GlassFish or Payara Micro | If Jakarta EE is a strategic choice, both are viable. The decision should be made on deployment model, runtime support expectations, observability needs, and team familiarity rather than assuming Spring Boot is the only modern option. |
| Existing Jakarta EE app that already uses WAR packaging and standard APIs | Payara Micro or Embedded GlassFish | Rewriting to Spring Boot is not automatically justified. A micro/embedded Jakarta runtime may preserve architecture and reduce migration risk while still giving a lighter deployment shape. |
| Existing Payara estate or team already comfortable with Payara operations | Payara Micro | Payara Micro is the natural first comparison point. In this lab, it was the strongest Jakarta EE result in the Phase 4 pressure run and had zero measured k6 check failures. |
| Existing GlassFish/Jakarta EE codebase where full app-server features are not needed | Embedded GlassFish | This is where Embedded GlassFish is most interesting: it gives a leaner executable shape while staying close to Jakarta EE APIs. I would test it before assuming the only path is Spring Boot migration. |
| Need the most familiar production playbook, docs, integrations, and operational conventions | Spring Boot | Spring Boot wins this axis. Even when another runtime performs well, Spring's ecosystem reduces uncertainty for common production work. |
| Need lower memory footprint in this lab's measured setup | Spring Boot | Spring Boot consistently used less RSS than the Jakarta runtimes in the measured local runs. Phase 4 fixed the heap budget, so this is not just default max-heap ergonomics. |
| Need a Jakarta EE alternative with the cleanest measured correctness under pressure in Phase 4 | Payara Micro | Payara Micro had zero measured k6 check failures at 25 and 100 VUs in Phase 4. The tradeoff is higher RSS and more runtime-specific interpretation work. |
| Need to challenge a migration assumption with evidence before rewriting | Run this lab first | The biggest lesson is not "pick runtime X." It is that runtime migration arguments should be tested with the application's real workload, data shape, and operational constraints. |

Decision risk matrix:

| Context | Migration/delivery risk | Practical guidance |
|---|---:|---|
| Greenfield, team already knows Spring | Low with Spring Boot, medium/high with Jakarta EE | Start with Spring Boot unless Jakarta EE is a deliberate organizational constraint. |
| Existing Spring estate | Low staying on Spring, high switching runtime without a strong reason | Do not switch because a benchmark looked interesting; require a platform reason. |
| Existing Jakarta EE estate | Medium staying and modernizing, high rewriting to Spring Boot | Benchmark Payara Micro or Embedded GlassFish before proposing a rewrite. |
| Existing Payara operations knowledge | Low/medium with Payara Micro | Payara Micro is the first Jakarta EE runtime I would test. |
| Existing GlassFish/Jakarta codebase without full app-server needs | Medium with Embedded GlassFish | Evaluate Embedded GlassFish as a lean executable path before dismissing GlassFish by reputation. |
| Production decision dominated by observability/support/hiring | Usually lower with Spring Boot for this team | Performance alone is not enough; operational maturity and team skill decide the risk. |

The narrow answer to "when would I use GlassFish or Payara instead of Spring Boot?" is:

- I would use Payara Micro when the organization already has Payara/Jakarta EE knowledge, wants WAR-based deployment, or needs a Jakarta EE micro runtime with strong pressure-run correctness in this lab's evidence.
- I would use Embedded GlassFish when the goal is to keep Jakarta EE APIs but move toward a lean executable model, especially for a team evaluating whether modern GlassFish is more viable than its reputation suggests.
- I would stay with Spring Boot for a greenfield API unless there is a deliberate Jakarta EE reason, because the development experience, ecosystem, memory footprint, and Phase 4 local performance all favor Spring Boot for this team.

For the post, the most defensible recommendation is not a single winner. It is a decision tree: Spring Boot is the default greenfield recommendation for this team; Payara Micro is the strongest Jakarta EE pressure-run result; Embedded GlassFish is the most interesting Jakarta EE surprise and deserves evaluation before dismissing modern GlassFish.

My practical decision after the experiment: if I were starting a new product with a team that already knows Spring, I would use Spring Boot. Not because Jakarta EE cannot solve the problem, but because delivery cost, documentation, hiring, integrations, and operations favor Spring for this team. If the organization already has Jakarta EE, WARs, Payara, or GlassFish, this experiment would make me pause before proposing a Spring Boot migration. Payara Micro and Embedded GlassFish do not win by default, but they justify a serious test before a rewrite.

## 10. Development Experience Journal

This section is intentionally subjective. The benchmark tables measure what happened on the tested machine and scripts. The development notes describe how the runtimes felt while building the same application. They should be read with an important caveat: this team had prior Spring Boot experience, while Embedded GlassFish and Payara Micro were first serious hands-on attempts in this lab.

| Area | Felt strongest | Notes |
|---|---|---|
| Fastest path from idea to working feature | Spring Boot | Spring Boot felt the most productive because the conventions were familiar: application config, controller tests, dependency setup, packaging, health/readiness, and datasource wiring all matched known patterns. That familiarity is not neutral evidence against Jakarta EE; it is part of the real-world adoption story. |
| Lowest surprise during normal CRUD/API work | Spring Boot | The Spring Boot implementation needed less runtime-specific ceremony. Most mistakes were ordinary application mistakes rather than container/runtime integration questions. |
| Jakarta EE standard model clarity | Embedded GlassFish and Payara Micro | Once the resource, CDI, JDBC, and packaging shape was in place, the Jakarta versions were straightforward and explicit. The APIs were not the problem. The extra work was around bootstrapping, deployment packaging, runtime logs, datasource wiring, and knowing which runtime behavior mattered. |
| Lean embedded Jakarta experience | Embedded GlassFish | Embedded GlassFish was the more interesting discovery. It made the Jakarta EE version feel closer to a Spring Boot-style executable runtime than expected. It required more manual setup, but the final shape was credible and understandable. |
| Micro runtime deployment shape | Payara Micro | Payara Micro felt pragmatic for deploying a WAR with a micro runtime. It also produced the cleanest Phase 4 correctness result under pressure by k6 failures, but development friction was higher than Spring Boot because the team had less prior experience and had to resolve runtime/JDK/logging details. |
| Operational confidence from logs | Spring Boot | Spring Boot had the least surprising operational story for this team. Embedded GlassFish and Payara Micro both emitted stderr warnings/errors that did not necessarily break HTTP behavior, but still required more interpretation before calling the run production-ready. |
| Most pleasant overall developer experience in this lab | Spring Boot | If the question is what felt best to build and iterate on, Spring Boot wins for this team. The ecosystem, docs familiarity, testing path, and defaults reduced cognitive load. |
| Most interesting alternative worth continuing | Embedded GlassFish | If the question is which result changed our assumptions the most, Embedded GlassFish did. It was more viable than expected as an embedded Jakarta EE option, especially for teams that value Jakarta standards and do not need a full application server experience. |
| Best Jakarta EE result in the final fair run | Payara Micro | In Phase 4, Payara Micro was the strongest Jakarta EE runtime at 100 VUs by p50 and throughput, and it had zero measured k6 check failures. Its tradeoff was higher RSS and more runtime interpretation work. |

The editorial conclusion for the post should therefore separate two axes:

- Measured Phase 4 performance: Spring Boot had the strongest local performance profile overall, while Payara Micro had the strongest Jakarta EE pressure-run profile and zero measured k6 check failures.
- Developer experience: Spring Boot felt clearly better for this team because of prior experience, conventions, and ecosystem familiarity.
- Technical curiosity: Embedded GlassFish deserves a serious mention because it made the embedded Jakarta EE path feel more realistic than expected, even though Phase 4 did not make it the final performance winner.

The honest wording is not "Spring Boot is always better" or "Jakarta EE is harder." A fair wording is: with our current experience, Spring Boot was the most comfortable and productive path; Payara Micro and Embedded GlassFish required more learning and more runtime-specific investigation, but both were capable of serving the same DB-backed API and are worth comparing when Jakarta EE standards, WAR deployment, or existing enterprise runtime knowledge matter.

## 11. Limitations

- Phase 1 is a modular monolith, not microservices.
- Phase 1 does not test Kafka, PostGIS, native image, Kubernetes, or cloud autoscaling.
- Results only apply to the tested dataset, machine, JVM, and configuration profile.
- Large dataset has bounded and realistic operational benchmarks. Phase 3 adds higher VU counts, DB query attribution, before/after RSS, and GC logs, but still runs on one workstation with short 30-second samples and no independent environment replication.
- Phase 4 improves local fairness with same-JDK execution, separated warmup, longer measured windows, fixed JVM budget, and explicit pool settings. It still runs on one workstation; external replication is Phase 5.
- Phase 4 is DB-heavy and does not isolate runtime behavior from PostgreSQL aggregation behavior, JDBC/pool behavior, Dockerized k6, or host-machine noise.
- Phase 5 Railway smoke on 2026-05-25 proved all three runtimes can deploy externally against a disposable Railway PostgreSQL service and pass `/ready`, tracking read, and 1 VU / 10s k6 smoke with zero check failures. Treat it as portability evidence only; see `shared/report/replications/phase5-railway-smoke-2026-05-25.md`.
- Spring Boot, Embedded GlassFish, and Payara Micro now use connection pooling. These rows still do not cover production tuning, clustering, observability, longer soak tests, or stress levels beyond the current 100 VU workload.
- Payara Micro was measured on an unsupported JDK in Phase 3. Phase 4 reran the fair comparison on Temurin 21 and the Payara preflight passed without the unsupported-JDK warning.
- Embedded GlassFish and Payara Micro emitted runtime stderr warnings/errors during startup. Phase 3 k6 observed no HTTP errors; Phase 4 preserved low-rate HTTP/check failures in the raw summaries. The report treats runtime logs and failed checks as operational evidence rather than ignoring them.
- The development experience journal is explicitly subjective and biased by prior Spring Boot familiarity. It is useful for the post narrative, but it is not benchmark evidence.
- The situational decision guide mixes benchmark evidence with subjective delivery judgment. It is meant for article framing and architecture discussion, not as a formal product recommendation for every organization.
- Railway evidence should be labelled as external portability smoke unless the same Phase 4 matrix is executed with preserved metadata. It should not be used as production performance evidence by itself.

## 12. Execution Policy

No runtime gets a result row until:

- its exact build command is committed;
- its exact run command is committed;
- `/health`, `/ready`, and `/shipments/TRK-00000001` return successful responses;
- the k6 scenario command is recorded;
- raw output is preserved.

## 13. Phase 1 Implementation Status

- Shared schema: implemented
- Small seed: implemented and validated with `scripts/init-db.ps1 -Dataset small`
- Medium seed: implemented and validated with `scripts/init-db.ps1 -Dataset medium`
- Large seed: implemented and validated with `scripts/init-db.ps1 -Dataset large`
- Spring Boot tracking read: implemented
- Spring Boot operations endpoints: implemented with DB-backed reads
- Spring Boot delayed shipments windowing: implemented with `limit`/`offset` validation
- Spring Boot event ingestion persistence: implemented against PostgreSQL
- Spring Boot k6 read workload: implemented, run with Dockerized k6, raw summary preserved
- Spring Boot mixed operational workload: implemented, run with Dockerized k6, raw summary preserved
- Startup probe: implemented; it measures elapsed readiness polling time after the runtime is started by the caller
- Embedded GlassFish resource slice: implemented
- Embedded GlassFish runtime launcher: verified with `org.glassfish.main.extras:glassfish-embedded-all:8.0.2`
- Embedded GlassFish tracking read: implemented against PostgreSQL
- Embedded GlassFish operations endpoints: implemented against PostgreSQL
- Embedded GlassFish delayed shipments windowing: implemented with `limit`/`offset` validation
- Embedded GlassFish PostgreSQL pooling: implemented with HikariCP
- Embedded GlassFish event ingestion persistence: implemented against PostgreSQL
- Embedded GlassFish k6 read workload: run with Dockerized k6, raw summary preserved
- Embedded GlassFish mixed operational workload: run with Dockerized k6, raw summary preserved
- Payara Micro resource slice: implemented
- Payara Micro runtime launcher: verified with `fish.payara.extras:payara-micro:7.2026.4`
- Payara Micro tracking read: implemented against PostgreSQL
- Payara Micro operations endpoints: implemented against PostgreSQL
- Payara Micro delayed shipments windowing: implemented with `limit`/`offset` validation
- Payara Micro PostgreSQL pooling: implemented with HikariCP
- Payara Micro event ingestion persistence: implemented against PostgreSQL
- Payara Micro k6 read workload: run with Dockerized k6, raw summary preserved
- Payara Micro mixed operational workload: run with Dockerized k6, raw summary preserved
- Packaged startup/RSS measurement: implemented and run for all three runtimes
- Bounded large operational workload: implemented and run with Dockerized k6 for all three runtimes
- Event ingestion workload: implemented against real persistence
- Event ingestion persistence: implemented in all three runtimes
- Large dataset benchmark: included for bounded operational workload
- Realistic operational benchmark: implemented and run three times per runtime on `large`

Full available validation on 2026-05-20 passed:

- `scripts/init-db.ps1 -Dataset small`
- `scripts/init-db.ps1 -Dataset medium`
- `scripts/init-db.ps1 -Dataset large`
- `.\scripts\prepare-runtimes.ps1`
- `mvn test`
- `.\scripts\run-app.ps1 -Runtime spring-boot -Port 18080`
- `.\scripts\run-app.ps1 -Runtime embedded-glassfish -Port 18081`
- `.\scripts\run-app.ps1 -Runtime payara-micro -Port 18082`
- `docker run --rm -i -v ${PWD}:/work -w /work grafana/k6 run --summary-export shared/report/raw/2026-05-20-spring-boot-read-tracking.json -e BASE_URL=http://host.docker.internal:18080 shared/benchmark/k6/read-tracking.js`
- `docker run --rm -i -v ${PWD}:/work -w /work grafana/k6 run --summary-export shared/report/raw/2026-05-20-spring-boot-mixed-operational-day.json -e BASE_URL=http://host.docker.internal:18080 shared/benchmark/k6/mixed-operational-day.js`
- `docker run --rm -i -v ${PWD}:/work -w /work grafana/k6 run --summary-export shared/report/raw/2026-05-20-embedded-glassfish-read-tracking.json -e BASE_URL=http://host.docker.internal:18081 shared/benchmark/k6/read-tracking.js`
- `docker run --rm -i -v ${PWD}:/work -w /work grafana/k6 run --summary-export shared/report/raw/2026-05-20-embedded-glassfish-mixed-operational-day.json -e BASE_URL=http://host.docker.internal:18081 shared/benchmark/k6/mixed-operational-day.js`
- `docker run --rm -i -v ${PWD}:/work -w /work grafana/k6 run --summary-export shared/report/raw/2026-05-20-payara-micro-read-tracking.json -e BASE_URL=http://host.docker.internal:18082 shared/benchmark/k6/read-tracking.js`
- `docker run --rm -i -v ${PWD}:/work -w /work grafana/k6 run --summary-export shared/report/raw/2026-05-20-payara-micro-mixed-operational-day.json -e BASE_URL=http://host.docker.internal:18082 shared/benchmark/k6/mixed-operational-day.js`
- `.\scripts\measure-runtime.ps1 -Runtime spring-boot -Port 18080 -Packaged -OutputPath shared\report\raw\2026-05-20-spring-boot-packaged-startup-rss.json`
- `.\scripts\measure-runtime.ps1 -Runtime embedded-glassfish -Port 18081 -Packaged -OutputPath shared\report\raw\2026-05-20-embedded-glassfish-packaged-startup-rss.json`
- `.\scripts\measure-runtime.ps1 -Runtime payara-micro -Port 18082 -Packaged -OutputPath shared\report\raw\2026-05-20-payara-micro-packaged-startup-rss.json`

Additional validation on 2026-05-21 passed:

- `mvn test`
- `.\scripts\prepare-runtimes.ps1`
- `.\scripts\init-db.ps1 -Dataset large`
- `.\scripts\run-k6.ps1 -Scenario bounded-operational-day -BaseUrl http://host.docker.internal:18080 -SummaryPath shared\report\raw\2026-05-21-spring-boot-large-bounded-operational-day.json -OperationsLimit 100 -UseDocker`
- `.\scripts\run-k6.ps1 -Scenario bounded-operational-day -BaseUrl http://host.docker.internal:18081 -SummaryPath shared\report\raw\2026-05-21-embedded-glassfish-large-bounded-operational-day.json -OperationsLimit 100 -UseDocker`
- `.\scripts\run-k6.ps1 -Scenario bounded-operational-day -BaseUrl http://host.docker.internal:18082 -SummaryPath shared\report\raw\2026-05-21-payara-micro-large-bounded-operational-day.json -OperationsLimit 100 -UseDocker`
- `mvn test`
- `.\scripts\prepare-runtimes.ps1`
- `.\scripts\init-db.ps1 -Dataset large`
- packaged smoke `POST /shipments/TRK-00000001/events` returned `202 Accepted` for Spring Boot, Embedded GlassFish, and Payara Micro
- `.\scripts\run-runtime-k6-repetitions.ps1 -Runtime spring-boot -Port 18080 -Scenario realistic-operational-day -Runs 3 -Dataset large`
- `.\scripts\run-runtime-k6-repetitions.ps1 -Runtime embedded-glassfish -Port 18081 -Scenario realistic-operational-day -Runs 3 -Dataset large`
- `.\scripts\run-runtime-k6-repetitions.ps1 -Runtime payara-micro -Port 18082 -Scenario realistic-operational-day -Runs 3 -Dataset large`

Additional validation on 2026-05-22 passed:

- `.\scripts\init-db.ps1 -Dataset small` with `pg_stat_statements` usability check
- `.\scripts\capture-postgres-stats.ps1 -OutputPath shared\report\raw\smoke-postgres-stats.txt -Strict`
- `.\scripts\run-phase3-matrix.ps1 -Runtime spring-boot -VuLevels 10 -Runs 1 -Duration 15s -UseDockerK6`
- `.\scripts\run-phase3-matrix.ps1 -Runtime all -VuLevels 10,25,50,100 -Runs 3 -Duration 30s -UseDockerK6 -Force`
- `.\scripts\summarize-phase3-results.ps1`
- `.\scripts\summarize-phase3-results.ps1 -AsMarkdown`
- `.\scripts\test-phase4-jdk-preflight.ps1 -Force` with Temurin 21
- `.\scripts\run-phase4-fairness-matrix.ps1 -Runtime spring-boot -VuLevels 25 -Runs 1 -WarmupDuration 10s -Duration 20s -UseDockerK6 -Force`
- `.\scripts\run-phase4-fairness-matrix.ps1 -Runtime embedded-glassfish -VuLevels 25 -Runs 1 -WarmupDuration 10s -Duration 20s -UseDockerK6 -Force`
- `.\scripts\run-phase4-fairness-matrix.ps1 -Runtime payara-micro -VuLevels 25 -Runs 1 -WarmupDuration 10s -Duration 20s -UseDockerK6 -Force`
- `.\scripts\run-phase4-fairness-matrix.ps1 -Runtime all -VuLevels 25,100 -Runs 3 -WarmupDuration 60s -Duration 180s -UseDockerK6 -Force`
- `.\scripts\summarize-phase3-results.ps1 -Pattern "shared\report\raw\2026-05-22-*-phase4-large-realistic-operational-day-vu-*-run-*-metadata.json" -AsMarkdown`

## 14. Next Plan Recommendation

Recommended next plan: external replication. Phase 4 is strong enough for the main local article because it has a supported JDK, fixed JVM budget, warmup, longer samples, pool metadata, and DB attribution. Production claims still need the same matrix on at least one independent machine or CI runner, plus cleaner runtime-log analysis.
