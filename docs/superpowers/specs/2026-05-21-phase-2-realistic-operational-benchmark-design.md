# Phase 2 Realistic Operational Benchmark Design

## Objective

Phase 2 turns the runtime lab from endpoint parity into a realistic operational benchmark. The goal is to answer:

> Which runtime behaves better when the same Java enterprise API mixes tracking reads, operational summaries, paginated delayed-shipment queries, and real event ingestion against PostgreSQL?

The benchmark must support a technical blog post that is honest, reproducible, and specific about its limits. It should not claim universal runtime superiority.

## Current Baseline

Phase 1 already provides:

- Spring Boot, Embedded GlassFish, and Payara Micro implementations.
- Same PostgreSQL schema and deterministic datasets.
- `small`, `medium`, and `large` seeds.
- Shared HTTP contract.
- k6 read, mixed, event-ingestion placeholder, and bounded operational scenarios.
- Packaged startup/RSS measurement.
- Raw JSON results preserved under `shared/report/raw`.

Phase 2 builds on this instead of replacing it.

## Scope

Phase 2 includes:

- Real `POST /shipments/{trackingId}/events` behavior in all three runtimes.
- A shared event-ingestion contract with request validation and consistent responses.
- A realistic k6 workload against the `large` dataset.
- Three measured runs per runtime for the main scenario.
- Minimal DB/JVM observability to explain bottlenecks.
- Report updates with raw results, limitations, and decision impact.

Phase 2 excludes:

- Kafka or async event streaming.
- Kubernetes, autoscaling, cloud deployment, or service mesh.
- Distributed tracing.
- Native image.
- Runtime-specific production tuning beyond matching fair defaults.

## Event Ingestion Behavior

Endpoint:

```http
POST /shipments/{trackingId}/events
Content-Type: application/json
```

Request body:

```json
{
  "type": "DELAYED",
  "locationCode": "BUE",
  "occurredAt": "2026-05-21T12:00:00Z"
}
```

Required behavior:

- Return `202 Accepted` when the event is stored and the shipment snapshot is updated.
- Return `404 Not Found` when `trackingId` does not exist.
- Return `400 Bad Request` for invalid event type, missing location, invalid timestamp, or malformed payload.
- Insert one row into `shipment_event`.
- Update `shipment_snapshot` for the shipment.
- Update `shipment.status` when event type implies a status transition.

Status transition rules:

| Event type | Shipment status | Snapshot delayed? | Delay minutes |
|---|---|---:|---:|
| RECEIVED | CREATED | false | 0 |
| LOADED | IN_TRANSIT | false | 0 |
| DEPARTED | IN_TRANSIT | false | 0 |
| ARRIVED | IN_TRANSIT | false | 0 |
| CUSTOMS_HOLD | HELD | true | computed |
| DELAYED | DELAYED | true | computed |
| DELIVERED | DELIVERED | false | 0 |

Delay computation:

- If the event is delayed and `occurredAt` is after `shipment.promised_delivery_at`, compute full minutes between promised delivery and event time.
- If the event is delayed before promised delivery, use `60` minutes as a minimum operational delay marker.
- `eta_at` should be `occurredAt + delay_minutes`.

This is deliberately simple. It is enough to create real writes, row updates, and transaction cost without turning the lab into a logistics engine.

## Shared Architecture

Each runtime should expose the same layers conceptually:

- HTTP resource/controller parses request and maps responses.
- Event service owns validation, transition rules, and transaction boundary.
- JDBC repository performs shipment lookup, event insert, snapshot upsert/update, and status update.

Spring Boot can use existing Spring idioms. GlassFish and Payara should keep the current Jakarta/JDBC style. The important rule is behavioral parity, not identical internal structure.

## Transaction Requirements

Event ingestion must be atomic:

- Do not insert an event if snapshot/status update fails.
- Do not update snapshot/status if event insert fails.
- Use one database connection and one transaction for the ingestion path.

For Spring Boot this can use `@Transactional` or explicit JDBC transaction handling. For GlassFish and Payara, explicit JDBC transaction handling is acceptable because the current lab already uses direct JDBC/HikariCP.

## Realistic k6 Scenario

Add a new scenario:

```text
realistic-operational-day
```

Traffic mix:

- 70% `GET /shipments/{trackingId}`
- 10% `GET /operations/delayed-shipments?limit=100&offset=0`
- 5% `GET /operations/route-delay-summary`
- 5% `GET /operations/customer-volume-summary`
- 10% `POST /shipments/{trackingId}/events`

Execution:

- Dataset: `large`.
- VUs: 10 for the first measured version.
- Duration: 30 seconds per run.
- Repetitions: 3 runs per runtime.
- One runtime active at a time.
- Raw summary exported for every run.

The event POST should target a bounded set of known tracking IDs from the large dataset to avoid accidental 404-heavy workloads. A small percentage of 404 probes can be added later, but not in the first Phase 2 scenario.

## Observability

Minimum required:

- k6 p50, p95, p99, throughput, error rate.
- Process RSS before or immediately after each run.
- PostgreSQL query statistics for the measured run.

Preferred if feasible:

- JVM GC log per runtime run.
- HikariCP pool usage if exposed with low effort.
- CPU sampling from process counters.

Database observability should start with `pg_stat_statements` if the Docker PostgreSQL setup supports it cleanly. If enabling it requires too much churn, Phase 2 may instead record `EXPLAIN (ANALYZE, BUFFERS)` for the key SQL paths and explicitly state the limitation.

## Result Aggregation

For each runtime and scenario:

- Keep raw k6 JSON per run.
- Add an aggregate summary table with median p95, median p99, median throughput, and worst error rate.
- Keep individual run rows available in the report or raw appendix.
- Do not rank runtimes from a single run.

Suggested raw file naming:

```text
shared/report/raw/2026-05-21-spring-boot-large-realistic-operational-day-run-1.json
shared/report/raw/2026-05-21-spring-boot-large-realistic-operational-day-run-2.json
shared/report/raw/2026-05-21-spring-boot-large-realistic-operational-day-run-3.json
```

## Testing Strategy

Before benchmarks:

- Unit/controller tests for valid event ingestion.
- Tests for missing shipment, invalid event type, invalid location, and invalid timestamp.
- Repository/integration test proving event insert plus snapshot/status update.
- Parity tests where practical: the same input should produce equivalent response and DB state across runtimes.

Before claiming completion:

- `mvn test`
- `scripts/init-db.ps1 -Dataset large`
- `scripts/prepare-runtimes.ps1`
- One smoke request for each runtime:
  - `/ready`
  - `/shipments/TRK-00000001`
  - `/operations/delayed-shipments?limit=100&offset=0`
  - `POST /shipments/{trackingId}/events`
- Three measured k6 runs per runtime.

## Reporting Rules

The blog/report should say:

- What was implemented.
- What was not implemented.
- Which runtime was easiest or hardest to wire.
- Which runtime had better steady-state behavior in this lab.
- Whether the observed difference is large enough to matter.
- Which conclusions are workstation-specific.

The report should not say:

- One runtime is universally faster.
- A 30-second local run predicts production.
- Startup/RSS alone determines architecture.
- Jakarta EE or Spring Boot is categorically better.

## Success Criteria

Phase 2 is complete when:

- All three runtimes implement real event ingestion with the same contract.
- The `realistic-operational-day` scenario runs successfully against all three runtimes on `large`.
- Each runtime has three raw result files.
- The report includes aggregated results and limitations.
- The next recommendation is based on observed evidence, not assumptions.

