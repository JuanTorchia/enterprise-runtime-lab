# Enterprise Runtime Lab

[![CI](https://github.com/JuanTorchia/enterprise-runtime-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/JuanTorchia/enterprise-runtime-lab/actions/workflows/ci.yml) [![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Reproducible JVM runtime lab for comparing Spring Boot, Embedded GlassFish, and Payara Micro on the same shipment intelligence workload.

**Result:** all three runtimes implement the same contract and can be compared from the versioned report and Compose topology. Start with the [runtime quickstart](examples/README.md).

## Phase 1 Scope

- PostgreSQL 16
- Shared shipment schema and deterministic seed data
- Same HTTP contract for all runtimes
- Spring Boot baseline
- Embedded GlassFish
- Payara Micro
- k6 benchmark scenarios
- Technical report with raw results and limitations
- Bounded large-dataset operational benchmark
- Phase 5 container replication path for Docker Compose and Railway

## Phase 5 Docker Compose and Railway

Run the containerized replication smoke with all three runtimes:

```powershell
.\scripts\run-phase5-compose.ps1 -Runtime all -Dataset large -Build -DownFirst
```

Add a short k6 smoke:

```powershell
.\scripts\run-phase5-compose.ps1 -Runtime all -Dataset large -RunK6 -Vus 25 -Duration 60s
```

Railway is supported as a multi-service deployment: one Railway PostgreSQL service, one seed service using `Dockerfile.seed`, and one runtime service per app using `Dockerfile.runtime` with `RUNTIME=spring-boot`, `RUNTIME=embedded-glassfish`, or `RUNTIME=payara-micro`.

See [docs/phase-5-railway-replication.md](docs/phase-5-railway-replication.md).

## Start PostgreSQL

```powershell
docker compose up -d postgres
```

The database listens on `localhost:55432` with database/user/password `shipments`.

Available deterministic datasets:

```powershell
.\scripts\init-db.ps1 -Dataset small   # 3 shipments
.\scripts\init-db.ps1 -Dataset medium  # 10,000 shipments
.\scripts\init-db.ps1 -Dataset large   # 100,000 shipments
```

## Run Spring Boot Baseline

```powershell
.\scripts\init-db.ps1 -Dataset small
.\scripts\run-app.ps1 -Runtime spring-boot
```

In another terminal:

```powershell
Invoke-RestMethod http://localhost:8080/shipments/TRK-00000001
.\scripts\run-k6.ps1 -Scenario read-tracking
```

If `k6` is not installed locally, use Docker:

```powershell
.\scripts\run-k6.ps1 -Scenario read-tracking -BaseUrl http://host.docker.internal:8080 -SummaryPath shared\report\raw\spring-boot-read-tracking.json -UseDocker
```

## Run Embedded GlassFish Baseline

```powershell
.\scripts\init-db.ps1 -Dataset small
.\scripts\run-app.ps1 -Runtime embedded-glassfish -Port 18081
```

In another terminal:

```powershell
Invoke-RestMethod http://localhost:18081/shipments/TRK-00000002
.\scripts\run-k6.ps1 -Scenario read-tracking -BaseUrl http://host.docker.internal:18081 -SummaryPath shared\report\raw\embedded-glassfish-read-tracking.json -UseDocker
```

The Embedded GlassFish runner uses `org.glassfish.main.extras:glassfish-embedded-all:8.0.2`, deploys the module WAR, and uses a HikariCP PostgreSQL pool so read benchmarks are not penalized by opening a database connection per request.

## Runtime Command Policy

All three Phase 1 runtimes have executable baseline commands:

```powershell
.\scripts\run-app.ps1 -Runtime spring-boot -Port 18080
.\scripts\run-app.ps1 -Runtime embedded-glassfish -Port 18081
.\scripts\run-app.ps1 -Runtime payara-micro -Port 18082
```

Payara Micro uses `fish.payara.extras:payara-micro:7.2026.4`, deploys the module WAR at `/`, and uses a HikariCP PostgreSQL pool to keep the DB access model comparable with the other runtimes.

For startup/RSS measurement, prepare artifacts once and run the packaged launcher:

```powershell
.\scripts\prepare-runtimes.ps1
.\scripts\measure-runtime.ps1 -Runtime spring-boot -Port 18080 -Packaged
.\scripts\measure-runtime.ps1 -Runtime embedded-glassfish -Port 18081 -Packaged
.\scripts\measure-runtime.ps1 -Runtime payara-micro -Port 18082 -Packaged
```

For the large dataset, use the bounded operational scenario so `/operations/delayed-shipments` returns a controlled window instead of every delayed row:

```powershell
.\scripts\init-db.ps1 -Dataset large
.\scripts\run-k6.ps1 -Scenario bounded-operational-day -BaseUrl http://host.docker.internal:18080 -SummaryPath shared\report\raw\spring-boot-large-bounded-operational-day.json -OperationsLimit 100 -UseDocker
```
