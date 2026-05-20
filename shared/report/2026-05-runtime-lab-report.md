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

Startup measurement uses `scripts/measure-startup.ps1` to poll a runtime health/readiness URL until HTTP 200. The `readyAfterMs` value measures elapsed polling time from script invocation. It is not full process launch time unless the caller starts the process and invokes the probe immediately. For now, the caller must start each runtime separately before running the probe.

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
- Dataset: `small`, 3 shipments
- k6 runner: Docker image `grafana/k6`
- Execution shape: one runtime active at a time for recorded rows

## 5. Raw Results

| Runtime | Dataset | Scenario | p50 | p95 | p99 | Throughput | Error rate | RSS | Notes |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|
| Spring Boot | small | read-tracking | 5.33 ms | 26.82 ms | 64.89 ms | 89.36 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-spring-boot-read-tracking.json` |
| Embedded GlassFish | small | read-tracking | 6.34 ms | 33.45 ms | 70.92 ms | 85.50 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-embedded-glassfish-read-tracking.json` |
| Payara Micro | small | read-tracking | 4.45 ms | 15.42 ms | 61.64 ms | 92.40 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-payara-micro-read-tracking.json` |
| Spring Boot | small | mixed-operational-day | 4.89 ms | 20.58 ms | 65.20 ms | 91.59 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-spring-boot-mixed-operational-day.json` |
| Embedded GlassFish | small | mixed-operational-day | 6.43 ms | 69.20 ms | 247.91 ms | 83.33 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-embedded-glassfish-mixed-operational-day.json` |
| Payara Micro | small | mixed-operational-day | 3.59 ms | 10.80 ms | 26.64 ms | 94.59 req/s | 0.00% | n/a | Raw: `shared/report/raw/2026-05-20-payara-micro-mixed-operational-day.json` |

The recorded rows were rerun after adding explicit `summaryTrendStats` to the k6 scenarios so p99 is preserved in raw JSON.

## 6. Implementation Friction

| Runtime | Build friction | DB config | Health/readiness | Logs | Metrics | Debugging notes |
|---|---|---|---|---|---|---|
| Spring Boot | Maven `spring-boot:run` works via `scripts/run-app.ps1` | Spring datasource config in `application.yml` | `/ready` endpoint available; startup probe polls it after caller starts runtime | | | Jar packaging and start commands must be validated before jar-based startup comparisons |
| Embedded GlassFish | WAR builds and runs with `glassfish-embedded-all:8.0.2` via `scripts/run-app.ps1` | JDBC repositories read PostgreSQL through an application-scoped HikariCP pool with system properties/env fallback | `/ready` endpoint available; startup probe polls it after caller starts runtime | | | Hikari needed explicit `org.postgresql.Driver` configuration inside Embedded GlassFish |
| Payara Micro | WAR builds and runs with `fish.payara.extras:payara-micro:7.2026.4` via `scripts/run-app.ps1` | JDBC repositories read PostgreSQL through an application-scoped HikariCP pool with system properties/env fallback | `/ready` endpoint available; startup probe polls it after caller starts runtime | | | CDI ambiguity appeared when both in-memory and JDBC repositories were beans; fixed by keeping in-memory repository test-only/manual |

## 7. Decision Matrix

| Situation | Recommended runtime | Reason |
|---|---|---|
| Ecosystem and hiring matter most | Spring Boot | To be validated by implementation and operations notes |
| Jakarta EE standard API is the priority | Embedded GlassFish | Viable in the tested slice: same DB-backed contract, same read and mixed k6 scenarios, low friction after launcher/pool config was documented |
| Jakarta EE micro runtime with production-oriented features | Payara Micro | Strong Phase 1 numbers on the small dataset, with a real launcher and same DB-backed contract; needs startup/RSS and larger datasets before making a production recommendation |

## 8. Limitations

- Phase 1 is a modular monolith, not microservices.
- Phase 1 does not test Kafka, PostGIS, native image, Kubernetes, or cloud autoscaling.
- Results only apply to the tested dataset, machine, JVM, and configuration profile.
- Jar-based startup comparisons are pending validation of each runtime's executable packaging and start command.
- The current dataset is intentionally small; latency numbers mainly validate functional and operational parity, not capacity.
- Spring Boot, Embedded GlassFish, and Payara Micro now use connection pooling. These rows still do not cover production tuning, clustering, observability, or larger datasets.

## 9. Execution Policy

No runtime gets a result row until:

- its exact build command is committed;
- its exact run command is committed;
- `/health`, `/ready`, and `/shipments/TRK-00000001` return successful responses;
- the k6 scenario command is recorded;
- raw output is preserved.

## 10. Phase 1 Implementation Status

- Shared schema: implemented
- Small seed: implemented and validated with `scripts/init-db.ps1 -Dataset small`
- Spring Boot tracking read: implemented
- Spring Boot operations endpoints: implemented with DB-backed reads
- Spring Boot k6 read workload: implemented, run with Dockerized k6, raw summary preserved
- Spring Boot mixed operational workload: implemented, run with Dockerized k6, raw summary preserved
- Startup probe: implemented; it measures elapsed readiness polling time after the runtime is started by the caller
- Embedded GlassFish resource slice: implemented
- Embedded GlassFish runtime launcher: verified with `org.glassfish.main.extras:glassfish-embedded-all:8.0.2`
- Embedded GlassFish tracking read: implemented against PostgreSQL
- Embedded GlassFish operations endpoints: implemented against PostgreSQL
- Embedded GlassFish PostgreSQL pooling: implemented with HikariCP
- Embedded GlassFish k6 read workload: run with Dockerized k6, raw summary preserved
- Embedded GlassFish mixed operational workload: run with Dockerized k6, raw summary preserved
- Payara Micro resource slice: implemented
- Payara Micro runtime launcher: verified with `fish.payara.extras:payara-micro:7.2026.4`
- Payara Micro tracking read: implemented against PostgreSQL
- Payara Micro operations endpoints: implemented against PostgreSQL
- Payara Micro PostgreSQL pooling: implemented with HikariCP
- Payara Micro k6 read workload: run with Dockerized k6, raw summary preserved
- Payara Micro mixed operational workload: run with Dockerized k6, raw summary preserved
- Event ingestion workload: implemented, but persistence endpoint is not implemented
- Event ingestion persistence: not included in first execution slice
- Medium and large datasets: not included in first execution slice

Full available validation on 2026-05-20 passed:

- `scripts/init-db.ps1 -Dataset small`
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

## 11. Next Plan Recommendation

Recommended next plan: add medium and large deterministic datasets, then rerun all three runtimes with startup time and RSS capture. The small dataset now establishes parity, not capacity.
