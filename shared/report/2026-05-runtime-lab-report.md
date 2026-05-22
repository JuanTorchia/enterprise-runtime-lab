# Enterprise Runtime Lab Report - May 2026

## 1. Question

In which operational situations is Embedded GlassFish a good decision compared with Spring Boot and Payara Micro for a modern Java enterprise API?

## 2. Compared Scope

Phase 1 compares:

- Spring Boot
- Embedded GlassFish
- Payara Micro

The shared application is `shipment-intelligence`: tracking reads, event ingestion, operational summaries, PostgreSQL persistence, health/readiness, and benchmark scripts.

## 3. Methodology

Every runtime must use:

- the same PostgreSQL schema;
- the same seed dataset;
- the same HTTP contract;
- the same k6 scenarios;
- documented build and run commands.

Results are invalid if a runtime implements a different behavior for the measured endpoint.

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
| Ecosystem and hiring matter most | Spring Boot | Still the default choice when team familiarity, library ecosystem, and operational conventions dominate. In this lab's Phase 2 workload it was not the fastest runtime, so performance should not be assumed without measurement. |
| Jakarta EE standard API is the priority | Embedded GlassFish | Strongest Phase 2 median latency/throughput in this workstation run with the same DB-backed contract and real event writes. It remains weaker on documentation/observability polish, but the runtime result is credible enough for a serious follow-up post. |
| Jakarta EE micro runtime with production-oriented features | Payara Micro | Middle result in Phase 2: better median p95/p99 than Spring Boot here, slower than Embedded GlassFish. Startup/RSS remains heavier than Spring Boot in this workstation run. |

## 9. Limitations

- Phase 1 is a modular monolith, not microservices.
- Phase 1 does not test Kafka, PostGIS, native image, Kubernetes, or cloud autoscaling.
- Results only apply to the tested dataset, machine, JVM, and configuration profile.
- Large dataset has bounded and realistic operational benchmarks. The realistic benchmark has three runs per runtime, but still lacks warmup separation, higher VU counts, per-run RSS, GC logs, DB query attribution, and percentile confidence intervals.
- Spring Boot, Embedded GlassFish, and Payara Micro now use connection pooling. These rows still do not cover production tuning, clustering, observability, or stress levels beyond the current 10 VU workload.

## 10. Execution Policy

No runtime gets a result row until:

- its exact build command is committed;
- its exact run command is committed;
- `/health`, `/ready`, and `/shipments/TRK-00000001` return successful responses;
- the k6 scenario command is recorded;
- raw output is preserved.

## 11. Phase 1 Implementation Status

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

## 12. Next Plan Recommendation

Recommended next plan: enable `pg_stat_statements`, capture per-run RSS and JVM GC logs, and run a ramp-up matrix at 10, 25, 50, and 100 VUs. Phase 2 is now strong enough for a serious post, but DB/JVM attribution is still needed before explaining why each runtime behaved the way it did.
