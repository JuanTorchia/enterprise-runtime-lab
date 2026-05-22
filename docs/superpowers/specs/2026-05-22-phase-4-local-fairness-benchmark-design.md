# Phase 4 Local Fairness Benchmark Design

## Goal

Phase 4 improves the local credibility of the runtime comparison before publishing the article. It addresses the main weaknesses left by Phase 3 without expanding into external replication.

The target outcome is a publishable local benchmark section that can say:

- all runtimes were measured with the same supported JDK baseline;
- warmup was separated from measured traffic;
- measured windows were long enough to reduce short-sample noise;
- JVM and database pool settings were explicit and comparable;
- PostgreSQL attribution, RSS, GC logs, stdout, and stderr remained attached to each measured run;
- external replication is intentionally deferred to Phase 5.

## Non-Goals

- Do not build a general-purpose benchmark platform.
- Do not add cloud or second-machine execution in Phase 4.
- Do not tune one runtime more aggressively than the others.
- Do not change the application HTTP contract or business behavior.
- Do not add new application features.
- Do not use native image, Kubernetes, Kafka, PostGIS, or autoscaling.

## Current Problem

Phase 3 is useful and serious, but it still has weaknesses that a careful reader can challenge:

- 30-second measured runs are short for JVM workloads.
- Warmup, JIT behavior, and connection pool stabilization are not separated enough from measurement.
- Payara Micro reported the runtime JDK as unsupported.
- Embedded GlassFish and Payara Micro produced startup stderr warnings/errors.
- JVM heap, GC, and pool choices are mostly inherited defaults.
- The result was collected on one workstation only.

Phase 4 addresses the first five points locally. The last point belongs to Phase 5.

## Scope

Phase 4 will run on the same workstation and repository, with the same three runtimes:

- Spring Boot
- Embedded GlassFish
- Payara Micro

The benchmark target remains `shipment-intelligence` with:

- PostgreSQL persistence;
- large dataset with 100,000 shipments;
- `realistic-operational-day` traffic mix;
- tracking reads, bounded delayed shipment reads, operational aggregations, and event writes;
- k6 thresholds that fail when checks fail.

## JDK Baseline

Phase 4 must use one JDK baseline for all three runtimes. The chosen JDK must avoid Payara's unsupported-JDK warning.

Recommended default:

- Use a current LTS JDK supported by Payara Micro 7 and compatible with Spring Boot and GlassFish.
- Record the exact `java -version` output into Phase 4 metadata before the matrix starts.
- Record the exact runtime startup log lines that identify the JVM.

The implementation plan must include an explicit verification step:

- start Payara Micro once with the selected JDK;
- check stderr for the unsupported-JDK warning;
- fail the Phase 4 preflight if that warning is still present.

## Warmup and Measurement Model

Phase 4 introduces a two-stage run for every runtime/VU/run tuple:

1. Runtime process starts once per runtime.
2. Database is initialized for the run.
3. Runtime readiness is verified.
4. A warmup k6 run executes against the same scenario and VU level.
5. `pg_stat_statements` is reset after warmup.
6. RSS is sampled before the measured run.
7. The measured k6 run executes.
8. RSS is sampled after the measured run.
9. PostgreSQL stats are captured.
10. Metadata links warmup, measured k6 summary, DB reset, DB stats, RSS, GC log, stdout, and stderr.

Recommended defaults:

- Warmup duration: `60s`
- Measurement duration: `180s`
- Operations limit: keep the existing limit unless the implementation shows it creates artificial starvation at longer duration.

The report must distinguish warmup from measured data. Warmup results are evidence of stabilization, not ranking data.

## Matrix

Phase 4 should avoid rerunning an unnecessarily large matrix. The goal is a stronger article, not exhaustive load testing.

Required matrix:

| VUs | Purpose | Runs |
|---:|---|---:|
| 25 | Normal operational load | 3 |
| 100 | Pressure load and main comparison | 3 |

Optional matrix:

| VUs | Purpose | Runs |
|---:|---|---:|
| 150 | Stress observation, not primary ranking | 3 |

The report must keep the 150 VU row out of the primary recommendation unless all runtimes complete it cleanly and the text clearly labels it as stress data.

## JVM Settings

Phase 4 should make JVM memory settings explicit and equal across runtimes.

Recommended default:

```text
-Xms512m
-Xmx512m
```

Rationale:

- Spring Boot had a much lower RSS in Phase 3 under default settings.
- Fixing heap size makes the comparison less about JVM default ergonomics and more about runtime behavior under the same ceiling.
- A 512 MB heap is tight enough to expose memory pressure but large enough for this application based on Phase 3 RSS.

GC should remain the same across runtimes. If the default JVM uses G1 for all runtimes, keep G1 and record it from GC logs. If explicit GC flags are added, they must be identical for all runtimes.

The report must separate:

- "default RSS" from Phase 3;
- "fixed JVM budget" from Phase 4.

## Database Pool Settings

Phase 4 should document and, where possible, align database pool settings.

Minimum required settings to record:

- maximum pool size;
- minimum idle;
- connection timeout;
- idle timeout;
- max lifetime.

If the same HikariCP configuration can be applied across all runtimes, Phase 4 should do it. If not, the report must explicitly state which runtime differs and why.

Recommended default:

```text
maximumPoolSize=20
minimumIdle=5
connectionTimeout=30000ms
idleTimeout=600000ms
maxLifetime=1800000ms
```

The implementation should avoid changing SQL, indexes, or endpoint behavior during Phase 4 unless a bug prevents fair measurement.

## PostgreSQL Settings

Phase 4 keeps the Phase 3 PostgreSQL observability setup:

- `pg_stat_statements` preloaded;
- `pg_stat_statements.track=all`;
- `/dev/shm` large enough for aggregation workload;
- strict failure if stats are unavailable.

Recommended additions:

- record PostgreSQL version into metadata;
- record effective shared memory setting into metadata;
- record whether the container was recreated before Phase 4.

Do not introduce aggressive PostgreSQL tuning in Phase 4. PostgreSQL should remain the shared bottleneck, not a separate tuning experiment.

## Evidence Files

Phase 4 raw evidence should use a new date-stamped prefix and must not overwrite Phase 3 evidence.

Each measured tuple should produce:

- measured k6 summary JSON;
- warmup k6 summary JSON;
- metadata JSON;
- PostgreSQL reset marker after warmup;
- PostgreSQL stats after measured run;
- RSS before measured run;
- RSS after measured run;
- runtime GC log;
- runtime stdout log;
- runtime stderr log.

Metadata must include:

- runtime;
- VUs;
- run number;
- dataset;
- scenario;
- warmup duration;
- measurement duration;
- operations limit;
- JDK version;
- JVM args;
- pool settings;
- PostgreSQL version/settings snapshot;
- relative paths to all evidence files.

No metadata path may be absolute.

## Reporting

The report should add a new section:

```markdown
## 5.3 Phase 4 Local Fairness Run
```

The section should:

- state that Phase 4 is the recommended basis for the article;
- preserve Phase 3 as the exploratory causal run;
- compare 25 VU normal load and 100 VU pressure load;
- show p50, p95, p99, throughput, error rate, check failures, RSS before/after, and relevant DB attribution;
- call out any stderr warnings that remain;
- explicitly state that external replication is deferred to Phase 5.

The decision matrix should be updated only if Phase 4 materially changes the interpretation.

## Acceptance Criteria

Phase 4 is complete when:

- all three runtimes run on the same selected JDK;
- Payara Micro no longer emits the unsupported-JDK warning during preflight;
- every required runtime/VU pair has 3 measured runs;
- warmup results are captured but not included in ranking metrics;
- every measured run has zero k6 check failures and zero HTTP error rate, or the report explicitly treats failures as results;
- `pg_stat_statements` is reset after warmup and before measurement;
- RSS, GC logs, stdout, stderr, DB stats, and k6 output are linked by metadata;
- summary script can produce a Phase 4 Markdown table;
- report includes Phase 4 interpretation and limitations;
- final verification runs `mvn test`, k6 inspect, summary generation, and evidence path validation.

## Phase 5 Boundary

External replication is intentionally out of scope for Phase 4.

Phase 5 should run the Phase 4 matrix on a second environment, such as:

- another physical workstation;
- a cloud VM;
- a CI runner with stable resources.

Phase 5 should compare whether the relative ranking holds across environments. Phase 4 only strengthens the local evidence enough for a serious first article.

## Risks

- A JDK supported by Payara may change Spring Boot or GlassFish behavior compared with Phase 3. This is acceptable if all runtimes share the same JDK.
- Fixed heap size may reduce Spring Boot's memory advantage from Phase 3. The report must explain that Phase 4 measures equal JVM budget, not default ergonomics.
- Longer runs may expose DB bottlenecks more strongly. This is useful evidence, but the report must avoid claiming runtime-only causality.
- Pool alignment may be imperfect. Any difference must be documented rather than hidden.

## Self-Review

- No external replication work is included.
- No production deployment changes are included.
- No application behavior changes are required.
- The JDK, warmup, duration, JVM flags, pool settings, and evidence requirements are explicit.
- The report wording is constrained to local evidence and avoids universal runtime ranking.
