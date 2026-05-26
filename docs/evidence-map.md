# Evidence map para el post

Este archivo mapea claims editoriales a evidencia concreta del repo. La idea es que el post pueda escribirse con trazabilidad y sin inventar experiencia o conclusiones.

## Version canonica

- Tag principal: `runtime-lab-final`
- Commit principal: `d176ed6`
- Estado local verificado: `master` limpio
- Remote: no configurado al momento de preparar este paquete editorial

## Reporte principal

Archivo:

- `shared/report/2026-05-runtime-lab-report.md`

Uso:

- fuente narrativa principal;
- contiene metodologia por fases;
- contiene tablas Phase 2, Phase 3, Phase 4;
- contiene decision guide;
- contiene development experience journal;
- contiene limitaciones.

## Claim: "La conclusion cambio al corregir la metodologia"

Evidencia:

- `shared/report/2026-05-runtime-lab-report.md`, seccion 2:
  - explica que Phase 2/3 favorecian mas a Embedded GlassFish;
  - explica que Phase 4 agrego JDK soportado, warmup, ventanas largas, JVM budget fijo, pool settings y DB attribution;
  - concluye que Spring Boot produjo el mejor perfil local bajo esa fase.

Uso en post:

- claim central del hook;
- no necesita tabla completa al inicio, pero si debe mostrar Phase 2 vs Phase 4.

## Claim: "Phase 2 favorecia a Embedded GlassFish"

Evidencia:

- Reporte: `shared/report/2026-05-runtime-lab-report.md`, seccion 5.1.
- Raw:
  - `shared/report/raw/2026-05-21-embedded-glassfish-large-realistic-operational-day-run-1.json`
  - `shared/report/raw/2026-05-21-embedded-glassfish-large-realistic-operational-day-run-2.json`
  - `shared/report/raw/2026-05-21-embedded-glassfish-large-realistic-operational-day-run-3.json`
  - equivalentes para Spring Boot y Payara Micro.

Numeros agregados:

| Runtime | Median p50 | Median p95 | Median p99 | Median throughput |
|---|---:|---:|---:|---:|
| Embedded GlassFish | 4.66 ms | 58.77 ms | 111.85 ms | 86.46 req/s |
| Payara Micro | 16.32 ms | 135.76 ms | 238.61 ms | 71.17 req/s |
| Spring Boot | 36.59 ms | 340.50 ms | 594.74 ms | 53.36 req/s |

Matiz obligatorio:

- no presentar como conclusion final;
- faltaba DB attribution y fairness mas fuerte.

## Claim: "Phase 3 agrego atribucion causal, pero aun no era la base final"

Evidencia:

- Reporte: seccion 5.2.
- Scripts:
  - `scripts/run-phase3-matrix.ps1`
  - `scripts/summarize-phase3-results.ps1`
  - `scripts/capture-postgres-stats.ps1`
- Raw:
  - `shared/report/raw/2026-05-22-*-large-realistic-operational-day-vu-*-run-*-metadata.json`
  - `shared/report/raw/2026-05-22-*-large-realistic-operational-day-vu-*-run-*-k6.json`
  - `shared/report/raw/2026-05-22-*-large-realistic-operational-day-vu-*-run-*-postgres-stats.txt`

Matiz obligatorio:

- Phase 3 observo Java 22.0.2 y Payara Micro registro warning de JDK no soportado;
- por eso Phase 4 es mas defendible.

## Claim: "La DB dominaba parte de la tail latency"

Evidencia:

- Reporte: seccion "Database Attribution".
- Datos destacados del reporte, 100 VUs run 2:

| Runtime | Calls | Total DB exec time | Mean DB exec time |
|---|---:|---:|---:|
| Embedded GlassFish | 648 | 55,488.67 ms | 85.63 ms |
| Payara Micro | 707 | 114,679.45 ms | 162.21 ms |
| Spring Boot | 691 | 116,075.25 ms | 167.98 ms |

Matiz obligatorio:

- esto no prueba que la diferencia sea solo DB;
- muestra que el sistema medido era DB-heavy;
- el runtime, JDBC, pooling, host y k6 tambien importan.

## Claim: "Phase 4 es la tabla principal"

Evidencia:

- Reporte: seccion 5.3.
- Scripts:
  - `scripts/run-phase4-fairness-matrix.ps1`
  - `scripts/summarize-phase3-results.ps1`
  - `scripts/test-phase4-jdk-preflight.ps1`
- Raw:
  - `shared/report/raw/2026-05-22-*-phase4-large-realistic-operational-day-vu-*-run-*-metadata.json`
  - `shared/report/raw/2026-05-22-*-phase4-large-realistic-operational-day-vu-*-run-*-k6.json`
  - `shared/report/raw/2026-05-22-*-phase4-large-realistic-operational-day-vu-*-run-*-warmup-k6.json`
  - `shared/report/raw/2026-05-22-*-phase4-large-realistic-operational-day-vu-*-run-*-postgres-stats.txt`

Controles:

- Temurin 21.0.10;
- `-Xms512m -Xmx512m`;
- warmup 60s;
- measurement 180s;
- VUs 25 y 100;
- 3 runs;
- `pg_stat_statements`;
- RSS before/after;
- runtime logs.

Tabla para el post:

| Runtime | VUs | Runs | Median p50 | Median p95 | Median p99 | Median throughput | Worst error rate | Check failures | Median RSS before |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Embedded GlassFish | 25 | 3 | 38.03 ms | 198.83 ms | 371.96 ms | 151.26 req/s | 0.00% | 0 | 579.1 MB |
| Embedded GlassFish | 100 | 3 | 320.12 ms | 540.00 ms | 677.23 ms | 229.28 req/s | 0.01% | 5 | 593.9 MB |
| Payara Micro | 25 | 3 | 33.10 ms | 188.16 ms | 336.77 ms | 156.48 req/s | 0.00% | 0 | 694.3 MB |
| Payara Micro | 100 | 3 | 204.61 ms | 588.31 ms | 870.53 ms | 284.29 req/s | 0.00% | 0 | 715.7 MB |
| Spring Boot | 25 | 3 | 4.59 ms | 66.92 ms | 110.03 ms | 213.13 req/s | 0.01% | 2 | 517.5 MB |
| Spring Boot | 100 | 3 | 149.36 ms | 341.69 ms | 473.41 ms | 372.56 req/s | 0.04% | 25 | 543.0 MB |

Matiz obligatorio:

- Spring Boot tuvo mejor perfil de latencia/throughput;
- Payara Micro tuvo cero check failures;
- los check failures de Spring Boot deben mencionarse.

## Claim: "Spring Boot tuvo menor RSS relativo"

Evidencia:

- Phase 3 RSS:
  - Spring Boot aprox. 212-265 MB before;
  - Embedded GlassFish aprox. 279-361 MB before;
  - Payara Micro aprox. 422-452 MB before.
- Phase 4 RSS before:
  - Spring Boot 517.5 MB a 25 VUs, 543.0 MB a 100 VUs;
  - Embedded GlassFish 579.1 MB a 25 VUs, 593.9 MB a 100 VUs;
  - Payara Micro 694.3 MB a 25 VUs, 715.7 MB a 100 VUs.

Matiz obligatorio:

- no decir "Spring Boot siempre consume menos memoria";
- decir "en este setup medido".

## Claim: "Payara Micro fue el Jakarta EE mas limpio bajo presion"

Evidencia:

- Phase 4:
  - Payara Micro check failures: 0 a 25 VUs y 0 a 100 VUs.
  - Embedded GlassFish: 0 a 25 VUs y 5 a 100 VUs.
  - Spring Boot: 2 a 25 VUs y 25 a 100 VUs.

Matiz obligatorio:

- "limpio" se refiere a k6 check failures en Phase 4;
- no implica "mejor runtime".

## Claim: "Embedded GlassFish fue la sorpresa"

Evidencia:

- Phase 2 favorecio a Embedded GlassFish.
- Phase 3 mantuvo buen p95/p99 en VUs altos.
- Development journal lo marca como "most interesting alternative worth continuing".

Matiz obligatorio:

- no decir que gano la fase final;
- decir que fue suficientemente viable como para no descartarlo.

## Claim: "Railway Phase 5 es portabilidad, no performance"

Evidencia:

- `docs/phase-5-railway-replication.md`
- `shared/report/replications/phase5-railway-smoke-2026-05-25.md`
- k6 smoke:
  - `shared/report/replications/phase5-railway-spring-boot-realistic-operational-day-vu-1.json`
  - `shared/report/replications/phase5-railway-embedded-glassfish-realistic-operational-day-vu-1.json`
  - `shared/report/replications/phase5-railway-payara-micro-realistic-operational-day-vu-1.json`

Matiz obligatorio:

- 1 VU / 10s no es benchmark;
- usar solo como "se despliega y responde fuera de mi maquina".

## Claims que no tienen evidencia suficiente

- Produccion real.
- Autoscaling.
- Kubernetes.
- Native image.
- Kafka o workloads async.
- Costo cloud.
- Seguridad.
- Observabilidad completa.
- Performance universal de runtimes.
- Recomendacion para todos los equipos.

## Checklist de escritura antes de publicar

- Usar Phase 4 como tabla principal.
- Incluir "como cambio la conclusion" con Phase 2/3/4.
- Incluir limitaciones.
- Citar tag `runtime-lab-final`.
- Reemplazar rutas locales por links del repo cuando haya remote.
- No usar Railway como performance.
- No ocultar check failures.
- No decir que runtime puro causo toda la diferencia.
- No vender una guerra Spring vs Jakarta.
