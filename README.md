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
