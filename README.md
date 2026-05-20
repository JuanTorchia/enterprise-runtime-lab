# Enterprise Runtime Lab

Reproducible JVM runtime lab for comparing Spring Boot, Embedded GlassFish, and Payara Micro on the same shipment intelligence workload.

## Phase 1 Scope

- PostgreSQL 16
- Shared shipment schema and deterministic seed data
- Same HTTP contract for all runtimes
- Spring Boot baseline
- Embedded GlassFish
- Payara Micro
- k6 benchmark scenarios
- Technical report with raw results and limitations

## Start PostgreSQL

```powershell
docker compose up -d postgres
```

The database listens on `localhost:55432` with database/user/password `shipments`.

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

Spring Boot and Embedded GlassFish have executable baseline commands. Payara Micro must not get placeholder benchmark results until its exact launcher command is verified and documented.
