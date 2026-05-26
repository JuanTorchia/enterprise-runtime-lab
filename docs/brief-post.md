# Brief editorial: Spring Boot vs Payara Micro vs Embedded GlassFish

## Titulo tentativo

El benchmark que me hizo cambiar de opinion sobre Jakarta EE en 2026

Alternativas:

- Spring Boot vs Jakarta EE: el benchmark justo cambio la conclusion
- Probe Spring Boot, Payara Micro y Embedded GlassFish con el mismo backend
- Modern Jakarta EE no esta muerto, pero Spring Boot sigue siendo mi default

## Tesis central

El experimento no demuestra que un runtime sea universalmente mejor. Demuestra algo mas util: una comparacion de runtimes cambia mucho cuando se corrige la metodologia. En las primeras fases, Embedded GlassFish parecia el ganador mas claro. Cuando se agregaron JDK soportado, warmup separado, ventanas mas largas, presupuesto JVM fijo, pool settings explicitos y atribucion de PostgreSQL, Spring Boot termino con el mejor perfil local para este equipo y workload.

La conclusion editorial defendible:

- Spring Boot sigue siendo el default pragmatico para greenfield si el equipo ya lo conoce.
- Payara Micro es la alternativa Jakarta EE mas fuerte en la corrida justa bajo presion, especialmente si ya existe conocimiento Payara/WAR.
- Embedded GlassFish fue la sorpresa tecnica: no gano la fase final, pero fue suficientemente viable como para no descartarlo por reputacion.
- El resultado mas importante no es "runtime X gano"; es que las decisiones de migracion deberian probarse contra el workload real, no contra intuiciones o benchmarks genericos.

## Contexto del experimento

Repo local: `C:\Users\jstor\develop\enterprise-runtime-lab`

Tag canonico para el post: `runtime-lab-final`

Commit final: `d176ed6`

Tags por etapa:

- `runtime-lab-phase-0-scaffold`
- `runtime-lab-phase-1-baseline`
- `runtime-lab-phase-2-realistic-benchmark`
- `runtime-lab-phase-3-causal-analysis`
- `runtime-lab-phase-4-fairness-matrix`
- `runtime-lab-phase-5-railway-smoke`
- `runtime-lab-final`

Nota de publicacion: el repo no tiene remote configurado todavia. Antes de publicar el post, agregar URL publica del repo y reemplazar las referencias locales por links a GitHub.

## Que se probo

Se implemento el mismo backend enterprise simplificado en tres runtimes:

- Spring Boot.
- Embedded GlassFish.
- Payara Micro.

El dominio del lab fue `shipment-intelligence`:

- tracking read por `trackingId`;
- resumenes operativos;
- delayed shipments paginado;
- event ingestion real contra PostgreSQL;
- health/readiness;
- PostgreSQL con dataset deterministico;
- k6 como generador de carga;
- medicion de RSS, GC logs, salida de runtime y atribucion de DB con `pg_stat_statements`.

## Evolucion metodologica

### Phase 1

Sirvio para tener paridad funcional inicial y comandos reproducibles. No debe usarse como conclusion del post porque era una base, no una comparacion madura.

### Phase 2

Agrego realistic operational benchmark con tres corridas por runtime. En esta etapa, Embedded GlassFish parecia muy fuerte:

| Runtime | Median p50 | Median p95 | Median p99 | Median throughput |
|---|---:|---:|---:|---:|
| Embedded GlassFish | 4.66 ms | 58.77 ms | 111.85 ms | 86.46 req/s |
| Payara Micro | 16.32 ms | 135.76 ms | 238.61 ms | 71.17 req/s |
| Spring Boot | 36.59 ms | 340.50 ms | 594.74 ms | 53.36 req/s |

Lectura editorial: buen gancho narrativo, pero no conclusion final. Todavia faltaban atribucion de DB, RSS por corrida, JDK soportado y controles de fairness mas fuertes.

### Phase 3

Agrego:

- VU matrix 10, 25, 50 y 100;
- 3 corridas por runtime/VU;
- `pg_stat_statements`;
- RSS antes/despues;
- GC logs;
- stdout/stderr de runtimes;
- checks k6 preservados.

Resultado: Embedded GlassFish siguio fuerte en tail latency a VUs altos, Payara Micro mostro throughput competitivo, Spring Boot mantuvo menor RSS. Pero aparecio un problema metodologico: algunas corridas estaban en Java 22 y Payara Micro advertia JDK no soportado.

Lectura editorial: Phase 3 es el momento en que el post puede decir "esto se puso interesante, pero todavia no era justo".

### Phase 4

Base principal del post.

Controles:

- Temurin 21.0.10 para todos;
- `-Xms512m -Xmx512m`;
- warmup separado;
- ventana medida de 180s;
- pool settings explicitos;
- `pg_stat_statements` reset despues del warmup;
- 3 corridas por runtime/VU;
- VUs 25 y 100.

Tabla principal recomendada:

| Runtime | VUs | Runs | Median p50 | Median p95 | Median p99 | Median throughput | Worst error rate | Check failures | Median RSS before |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Spring Boot | 25 | 3 | 4.59 ms | 66.92 ms | 110.03 ms | 213.13 req/s | 0.01% | 2 | 517.5 MB |
| Payara Micro | 25 | 3 | 33.10 ms | 188.16 ms | 336.77 ms | 156.48 req/s | 0.00% | 0 | 694.3 MB |
| Embedded GlassFish | 25 | 3 | 38.03 ms | 198.83 ms | 371.96 ms | 151.26 req/s | 0.00% | 0 | 579.1 MB |
| Spring Boot | 100 | 3 | 149.36 ms | 341.69 ms | 473.41 ms | 372.56 req/s | 0.04% | 25 | 543.0 MB |
| Payara Micro | 100 | 3 | 204.61 ms | 588.31 ms | 870.53 ms | 284.29 req/s | 0.00% | 0 | 715.7 MB |
| Embedded GlassFish | 100 | 3 | 320.12 ms | 540.00 ms | 677.23 ms | 229.28 req/s | 0.01% | 5 | 593.9 MB |

Lectura editorial:

- A 25 VUs, Spring Boot queda claramente adelante en mediana de latencia y throughput.
- A 100 VUs, Spring Boot tambien tiene mejor p95/p99 y throughput mediano.
- Payara Micro fue el Jakarta EE mas limpio por check failures en Phase 4.
- Embedded GlassFish sigue siendo viable, pero ya no lidera cuando se ajusta la metodologia.
- Los check failures de Spring Boot no deben ocultarse; hay que mencionarlos como parte de la evidencia.

### Phase 5

Sirve como portabilidad, no como benchmark principal.

Railway smoke el 2026-05-25:

- los tres runtimes desplegaron contra Railway PostgreSQL disposable;
- pasaron `/ready`;
- pasaron tracking read;
- pasaron k6 smoke 1 VU / 10s sin check failures;
- evidencia en `shared/report/replications/phase5-railway-smoke-2026-05-25.md`.

Uso editorial: "ademas de correr en mi maquina, pude llevarlo a Railway como smoke reproducible". No usarlo para claims de performance.

## Claim ledger

### Claims permitidos

- "En Phase 2 y Phase 3, Embedded GlassFish parecia mas fuerte bajo este workload local."
- "Phase 4 cambio la conclusion al agregar JDK soportado, warmup separado, ventana mas larga, JVM budget fijo y DB attribution."
- "En Phase 4, Spring Boot tuvo el mejor perfil local de mediana de latencia y throughput para este workload."
- "Payara Micro fue el runtime Jakarta EE mas fuerte en Phase 4 por ausencia de k6 check failures."
- "Embedded GlassFish fue viable y mas interesante de lo esperado como opcion Jakarta EE embebida."
- "Spring Boot fue el default mas pragmatico para este equipo por performance local, menor RSS relativo, experiencia previa, ecosistema y operacion."
- "Railway Phase 5 prueba portabilidad basica, no performance de produccion."

### Claims que requieren matiz

- "Spring Boot gano": usar solo si se aclara "en Phase 4, en este workload, en esta maquina, con estos controles".
- "Jakarta EE es viable": aclarar que se implemento el mismo contrato funcional, pero hubo mas friccion de wiring, packaging, logs y runtime interpretation.
- "Payara Micro fue mas correcto": aclarar que se refiere a check failures de k6 en Phase 4, no a una garantia general.
- "Embedded GlassFish sorprendio": aclarar que sorprendio por viabilidad y Phase 3, no porque sea el runtime recomendado final.

### Claims prohibidos

- "Spring Boot es siempre mas rapido."
- "Jakarta EE esta muerto."
- "GlassFish gano el benchmark."
- "Payara Micro es mejor que Spring Boot."
- "Railway demostro performance de produccion."
- "Este benchmark decide que runtime deberia usar cualquier equipo."
- "La diferencia es causada solo por el runtime." La DB, JDBC, pool, k6 Docker y host tambien forman parte del sistema medido.

## Limites honestos que deben aparecer

- Una sola workstation para Phase 4.
- Workload DB-heavy; no aisla runtime puro.
- No hay Kafka, PostGIS, native image, Kubernetes ni autoscaling.
- No hay soak test largo.
- Phase 5 es smoke externo, no matriz de performance.
- La experiencia de desarrollo esta sesgada por familiaridad previa con Spring Boot.
- Runtime logs de Jakarta requieren interpretacion y no deben esconderse.
- Los check failures de Phase 4 son evidencia preservada, pero no tienen root cause completamente probado.

## Voz y posicion

Usar primera persona tecnica y sobria:

- "Yo esperaba una conclusion mas simple."
- "La primera corrida me hizo mirar a GlassFish de otra manera."
- "Cuando ajuste la metodologia, la historia cambio."
- "No sali pensando que Jakarta EE no sirve. Sali pensando que Spring Boot sigue siendo mi default si no hay una razon organizacional fuerte para otra cosa."

Evitar:

- fanatismo Spring;
- nostalgia Jakarta;
- lenguaje de benchmark absoluto;
- tono de guerra de frameworks;
- frases tipo "la verdad definitiva".

## Resultado esperado para el lector

El lector deberia llevarse una decision tree:

- Greenfield con equipo Spring: Spring Boot.
- Organizacion con Payara/Jakarta/WAR: probar Payara Micro antes de migrar.
- Codigo Jakarta que quiere ejecutable mas liviano: evaluar Embedded GlassFish.
- Discusion de migracion: correr un benchmark propio antes de decidir.

## Assets recomendados para el post

- Tabla Phase 4 principal.
- Mini tabla "como cambio la conclusion":
  - Phase 2: GlassFish parecia ganador.
  - Phase 3: GlassFish fuerte, Spring menor RSS, Payara competitivo.
  - Phase 4: Spring Boot mejor perfil local controlado.
  - Phase 5: smoke externo exitoso.
- Decision tree textual.
- Mapa de limitaciones.

## Siguiente paso para el blog core

Usar este brief junto con:

- `docs/post-outline.md`
- `docs/evidence-map.md`
- `shared/report/2026-05-runtime-lab-report.md`

Cuando el repo tenga remote publico, agregar:

- URL del repo;
- URL del tag `runtime-lab-final`;
- URL del commit `d176ed6`;
- links directos a raw evidence clave.
