# Phase 5 Railway and Compose Replication

Phase 5 validates that the benchmark lab can run outside the original workstation without paid infrastructure. The goal is reproducibility, not a universal production benchmark.

Use a dedicated disposable PostgreSQL database. The seed container resets benchmark tables with `DROP TABLE ... CASCADE`; it must not point at a shared or production database.

## What Phase 5 Adds

- A Docker runtime image that can run:
  - `spring-boot`
  - `embedded-glassfish`
  - `payara-micro`
- A Docker seed image for the shared PostgreSQL schema and deterministic datasets.
- `compose.phase5.yml` for local or server replication.
- Railway-ready runtime configuration using the same Dockerfile and a Railway PostgreSQL service.

## Local Compose Replication

Build and start all three runtimes with the large dataset:

```powershell
.\scripts\run-phase5-compose.ps1 -Runtime all -Dataset large -Build -DownFirst
```

The services expose:

| Runtime | URL |
| --- | --- |
| Spring Boot | `http://localhost:18080` |
| Embedded GlassFish | `http://localhost:18081` |
| Payara Micro | `http://localhost:18082` |

Smoke check:

```powershell
Invoke-RestMethod http://localhost:18080/ready
Invoke-RestMethod http://localhost:18081/ready
Invoke-RestMethod http://localhost:18082/ready
```

Run a short k6 replication smoke:

```powershell
.\scripts\run-phase5-compose.ps1 -Runtime all -Dataset large -RunK6 -Vus 25 -Duration 60s
```

Summarize the generated k6 files:

```powershell
.\scripts\summarize-k6-results.ps1 -Pattern "shared\report\replications\phase5-compose-*.json"
```

For the full Phase 4 fairness matrix, keep using:

```powershell
.\scripts\run-phase4-fairness-matrix.ps1 -Runtime all -VuLevels 25,100 -Runs 3 -UseDockerK6 -Force
```

Phase 5 Compose smoke is intentionally shorter. It proves the containerized protocol works on another host. It does not replace the longer Phase 4 benchmark matrix.

The current Phase 4 harness preserves full k6 console output for future runs. Older raw Phase 4 artifacts preserve k6 summary JSON and metadata, but not complete k6 stdout/stderr.

## Direct Docker Compose

For contributors who do not want the wrapper script:

```powershell
$env:SEED_DATASET = "large"
docker compose -f compose.phase5.yml up --build
```

Run k6 against one service:

```powershell
$env:TARGET_BASE_URL = "http://spring-boot:8080"
$env:VUS = "25"
$env:DURATION = "60s"
$env:K6_SUMMARY_PATH = "shared/report/replications/phase5-compose-spring-boot.json"
docker compose -f compose.phase5.yml --profile benchmark run --rm k6
```

## Railway Deployment Model

Railway should be configured as a multi-service project, not as a single Docker Compose deployment.

Use a dedicated Railway project and a disposable Railway PostgreSQL service. The `seed` service is destructive by design and should only run against the benchmark database.

Recommended services:

| Railway service | Source | Dockerfile | Required variables |
| --- | --- | --- | --- |
| `postgres` | Railway PostgreSQL plugin | Managed by Railway | Railway creates `PGHOST`, `PGPORT`, `PGDATABASE`, `PGUSER`, `PGPASSWORD` |
| `seed` | This repo | `Dockerfile.seed` | `SEED_DATASET=large` plus PostgreSQL variables |
| `spring-boot` | This repo | `Dockerfile.runtime` | `RUNTIME=spring-boot`, PostgreSQL variables |
| `embedded-glassfish` | This repo | `Dockerfile.runtime` | `RUNTIME=embedded-glassfish`, PostgreSQL variables |
| `payara-micro` | This repo | `Dockerfile.runtime` | `RUNTIME=payara-micro`, PostgreSQL variables |

The runtime entrypoint accepts Railway PostgreSQL variables directly:

- `PGHOST`
- `PGPORT`
- `PGDATABASE`
- `PGUSER`
- `PGPASSWORD`

It converts them to:

- `SHIPMENT_DB_URL`
- `SHIPMENT_DB_USER`
- `SHIPMENT_DB_PASSWORD`
- Spring datasource variables for Spring Boot

It also accepts `DATABASE_URL` for the common `postgresql://user:password@host:port/database` case. Prefer the `PG*` variables when passwords contain URL-encoded special characters, because shell parsing cannot safely decode every URI form.

If a Railway environment exposes a full JDBC URL directly, set:

```text
SHIPMENT_DB_URL=jdbc:postgresql://<host>:<port>/<database>
SHIPMENT_DB_USER=<user>
SHIPMENT_DB_PASSWORD=<password>
```

## Railway Setup Steps

1. Create a Railway project.
2. Add a PostgreSQL service.
3. Add one service from this repo for `seed`.
4. Configure `seed`:
   - Dockerfile path: `Dockerfile.seed`
   - Variables copied/reference-linked from the PostgreSQL service:
     - `PGHOST`
     - `PGPORT`
     - `PGDATABASE`
     - `PGUSER`
     - `PGPASSWORD`
   - `SEED_DATASET=large`
5. Deploy `seed` once and verify it exits successfully.
6. Add one service per runtime from this repo.
7. Configure each runtime service:
   - Dockerfile path: `Dockerfile.runtime`
   - `RUNTIME=spring-boot`, `RUNTIME=embedded-glassfish`, or `RUNTIME=payara-micro`
   - same PostgreSQL variables
   - `PORT=8080`
   - `JAVA_OPTS=-Xms512m -Xmx512m`
8. Deploy each runtime.
9. Open the public Railway URL for each service and verify:

```text
/ready
/shipments/TRK-00000001
/operations/customer-volume?limit=100
```

Or run the smoke script from this repository:

```powershell
.\scripts\test-phase5-railway-smoke.ps1 `
  -SpringBootUrl "https://<spring-service>.up.railway.app" `
  -EmbeddedGlassFishUrl "https://<glassfish-service>.up.railway.app" `
  -PayaraMicroUrl "https://<payara-service>.up.railway.app"
```

Add `-RunK6` for a short public-URL k6 smoke:

```powershell
.\scripts\test-phase5-railway-smoke.ps1 `
  -SpringBootUrl "https://<spring-service>.up.railway.app" `
  -RunK6 `
  -Vus 1 `
  -Duration 10s
```

## Railway Benchmark Policy

Railway results should be labelled as:

```text
phase5-railway-smoke
```

They should not be mixed into the Phase 4 local fairness table unless the same matrix is run with preserved metadata:

- same dataset
- same runtime versions
- same JVM memory budget
- same VU levels
- same run count
- same k6 scenario
- machine/container metadata
- raw k6 summaries
- runtime logs

For the blog post, use Railway as evidence that the project is deployable and externally reproducible. Use Phase 4 as the main controlled local benchmark unless Phase 5 later captures a full external matrix.

Minimum metadata for a Railway smoke:

- git commit;
- Railway project/environment name;
- Railway region;
- service list;
- dataset;
- runtime versions;
- Java/JVM settings;
- public URLs used for smoke;
- `/ready` results;
- k6 smoke summary, if run;
- startup logs;
- shutdown/removal evidence after the smoke.

## Cost Control

- Do not keep all three Railway runtime services running indefinitely.
- Deploy and test one runtime at a time if free credits are tight.
- Stop or remove services after capturing smoke evidence.
- Keep benchmark output in the repo or PR artifacts, not in a paid hosted dashboard.
