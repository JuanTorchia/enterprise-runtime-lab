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

Current workstation note: k6 is not installed in PATH, so benchmark results are pending.

## 5. Raw Results

| Runtime | Dataset | Scenario | p50 | p95 | p99 | Throughput | Error rate | RSS | Notes |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|

No result rows are recorded yet because k6 has not been run and raw output has not been preserved.

## 6. Implementation Friction

| Runtime | Build friction | DB config | Health/readiness | Logs | Metrics | Debugging notes |
|---|---|---|---|---|---|---|
| Spring Boot | | | `/ready` endpoint available; startup probe polls it after caller starts runtime | | | Jar packaging and start commands must be validated before jar-based startup comparisons |
| Embedded GlassFish | | | | | | |
| Payara Micro | | | | | | |

## 7. Decision Matrix

| Situation | Recommended runtime | Reason |
|---|---|---|
| Ecosystem and hiring matter most | Spring Boot | To be validated by implementation and operations notes |
| Jakarta EE standard API is the priority | Embedded GlassFish | To be validated by implementation and operations notes |
| Jakarta EE micro runtime with production-oriented features | Payara Micro | To be validated by implementation and operations notes |

## 8. Limitations

- Phase 1 is a modular monolith, not microservices.
- Phase 1 does not test Kafka, PostGIS, native image, Kubernetes, or cloud autoscaling.
- Results only apply to the tested dataset, machine, JVM, and configuration profile.
- Jar-based startup comparisons are pending validation of each runtime's executable packaging and start command.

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
- Spring Boot k6 read workload: implemented, but k6 is not installed or run on the current workstation
- Startup probe: implemented; it measures elapsed readiness polling time after the runtime is started by the caller
- Embedded GlassFish resource slice: implemented, runtime launcher pending verification
- Payara Micro resource slice: implemented, runtime launcher pending verification
- Event ingestion workload: implemented, but persistence endpoint is not implemented
- Event ingestion persistence: not included in first execution slice
- Medium and large datasets: not included in first execution slice

Full available validation on 2026-05-20 passed:

- `scripts/init-db.ps1 -Dataset small`
- `mvn test`

## 11. Next Plan Recommendation

Recommended next plan: verify the Embedded GlassFish runtime launcher and add the PostgreSQL-backed repository for that slice. This directly addresses the Ondro/GlassFish decision point before expanding benchmark coverage or implementing medium and large datasets.
