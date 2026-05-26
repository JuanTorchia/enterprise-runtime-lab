# Phase 5 Railway Smoke - 2026-05-25

This is external portability smoke evidence, not a production benchmark and not part of the Phase 4 local fairness matrix.

## Railway Context

- Project: `benchmarks-temp`
- Project ID: `5e87911d-0a03-4bc4-9f66-521fd62f5930`
- Environment: `production`
- Environment ID: `87fe4bff-07fd-4ed5-82b2-80712abf16b9`
- Region: `us-east4-eqdc4a`
- Git commit deployed from local CLI: `d5ffdef`
- Dataset: `large`
- Seed result: `100000` shipments loaded
- JVM settings: `JAVA_OPTS=-Xms512m -Xmx512m`
- Database: dedicated disposable Railway PostgreSQL service

## Services

| Service | Dockerfile | Runtime variable | Status |
| --- | --- | --- | --- |
| `Postgres` | Railway PostgreSQL image | n/a | `SUCCESS` |
| `seed` | `Dockerfile.seed` | `SEED_DATASET=large` | `SUCCESS`, exited after seed |
| `spring-boot` | `Dockerfile.runtime` | `RUNTIME=spring-boot` | `SUCCESS` |
| `embedded-glassfish` | `Dockerfile.runtime` | `RUNTIME=embedded-glassfish` | `SUCCESS` |
| `payara-micro` | `Dockerfile.runtime` | `RUNTIME=payara-micro` | `SUCCESS` |

## Public Smoke URLs

| Runtime | URL |
| --- | --- |
| Spring Boot | `https://spring-boot-production-993f.up.railway.app` |
| Embedded GlassFish | `https://embedded-glassfish-production.up.railway.app` |
| Payara Micro | `https://payara-micro-production.up.railway.app` |

HTTP smoke passed for all three runtimes:

- `/ready`
- `/shipments/TRK-00000001`

## k6 Smoke

Command shape:

```powershell
.\scripts\test-phase5-railway-smoke.ps1 `
  -SpringBootUrl "https://spring-boot-production-993f.up.railway.app" `
  -EmbeddedGlassFishUrl "https://embedded-glassfish-production.up.railway.app" `
  -PayaraMicroUrl "https://payara-micro-production.up.railway.app" `
  -RunK6 `
  -Vus 1 `
  -Duration 10s
```

| Runtime | p50 ms | p95 ms | p99 ms | RPS | Error rate | Check failures | Raw file |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Spring Boot | 165.73 | 191.65 | 234.52 | 3.53 | 0.00% | 0 | `phase5-railway-spring-boot-realistic-operational-day-vu-1.json` |
| Embedded GlassFish | 168.50 | 210.62 | 228.44 | 3.37 | 0.00% | 0 | `phase5-railway-embedded-glassfish-realistic-operational-day-vu-1.json` |
| Payara Micro | 176.14 | 260.90 | 288.66 | 3.34 | 0.00% | 0 | `phase5-railway-payara-micro-realistic-operational-day-vu-1.json` |

## Log Notes

- Spring Boot started on Java 21.0.11 and exposed Tomcat on port 8080.
- Embedded GlassFish started on port 8080 and deployed the WAR at `/`; Railway classifies many GlassFish startup lines as `error` because they are emitted on stderr.
- Payara Micro 7.2026.4 reported ready after startup and exposed port 8080; Railway likewise classifies many Payara lines as `error` because they are emitted on stderr.
- Both Jakarta runtimes still show operational log noise. This should remain part of the report's development/operations experience section.

## Policy

Use this evidence only as `phase5-railway-smoke`: it proves external deployability and basic behavior on Railway. It does not replace Phase 4 controlled local benchmark data.
