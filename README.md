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

Note: `k6` must be installed and available in `PATH` before running benchmark scenarios.

## Runtime Command Policy

Spring Boot is the first executable baseline. Embedded GlassFish and Payara Micro must not get placeholder benchmark results until their exact launcher commands are verified and documented.
