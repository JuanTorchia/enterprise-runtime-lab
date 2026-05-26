# Outline para post AAA

## Working title

El benchmark que me hizo cambiar de opinion sobre Jakarta EE en 2026

## Promesa del post

No es otro post de "Spring Boot vs Jakarta EE". Es una historia de metodologia: una primera medicion parecia favorecer a Embedded GlassFish, pero cuando hice el benchmark mas justo, la conclusion cambio. El objetivo es mostrar como decidir runtimes con evidencia y no con prejuicios.

## Hook inicial

Arrancar con una escena honesta:

"La primera tabla me dejo incomodo: Embedded GlassFish parecia ganarle a Spring Boot en el workload realista. Si hubiese publicado ahi, el post habria tenido mas punch, pero tambien habria sido metodologicamente flojo. Entonces agregue lo que faltaba: JDK soportado, warmup separado, ventanas mas largas, heap fijo, pool settings explicitos y `pg_stat_statements`. La conclusion cambio."

## Estructura recomendada

### 1. Por que hice este experimento

Objetivo:

- cuestionar una idea facil: "Spring Boot siempre es la opcion obvia";
- revisar si Jakarta EE moderno todavia tiene lugar;
- evitar benchmark de juguete con "hello world";
- usar un backend con DB, writes, reads, operaciones y carga mixta.

Mensaje clave:

> No queria medir el framework en abstracto. Queria medir una API enterprise chica pero realista.

### 2. El sistema que implemente

Describir `shipment-intelligence`:

- PostgreSQL;
- tracking read;
- delayed shipments;
- route delay summary;
- customer volume summary;
- event ingestion;
- health/readiness;
- mismo contrato HTTP;
- misma DB;
- mismos scripts k6.

No entrar demasiado en codigo. El post no deberia ser tutorial de implementacion.

### 3. La primera conclusion parecia favorecer a GlassFish

Usar Phase 2 como giro narrativo, no como tabla final.

Tabla chica:

| Runtime | Median p95 | Median throughput |
|---|---:|---:|
| Embedded GlassFish | 58.77 ms | 86.46 req/s |
| Payara Micro | 135.76 ms | 71.17 req/s |
| Spring Boot | 340.50 ms | 53.36 req/s |

Texto:

- "Si paraba aca, el titulo facil era que GlassFish habia vuelto."
- "Pero faltaban demasiadas cosas para confiar en ese headline."

### 4. Que estaba incompleto en esa medicion

Listar con claridad:

- falta de `pg_stat_statements`;
- RSS no capturado por corrida;
- JDK no uniformemente defendible;
- muestras cortas;
- sin warmup separado;
- pool/runtime settings menos explicitos;
- atribucion causal debil.

Mensaje:

> Una tabla puede ser verdadera y aun asi no ser suficiente para tomar una decision.

### 5. Phase 3: la comparacion se volvio mas interesante

Explicar:

- VU matrix 10/25/50/100;
- 3 corridas;
- DB attribution;
- GC logs;
- RSS antes/despues.

Idea:

- GlassFish seguia muy fuerte en tail latency bajo el setup de Phase 3.
- Spring Boot tenia mucho menor RSS.
- Payara Micro competia en throughput.
- Pero el warning de JDK no soportado y los logs obligaban a una fase mas justa.

No convertir Phase 3 en la conclusion principal.

### 6. Phase 4: el benchmark justo

Esta es la seccion central.

Controles:

- Temurin 21.0.10;
- `-Xms512m -Xmx512m`;
- 60s warmup;
- 180s measurement;
- pool settings capturados;
- `pg_stat_statements`;
- 3 corridas por runtime/VU;
- VUs 25 y 100.

Tabla principal:

| Runtime | VUs | Median p50 | Median p95 | Median p99 | Median throughput | Check failures | RSS before |
|---|---:|---:|---:|---:|---:|---:|---:|
| Spring Boot | 25 | 4.59 ms | 66.92 ms | 110.03 ms | 213.13 req/s | 2 | 517.5 MB |
| Payara Micro | 25 | 33.10 ms | 188.16 ms | 336.77 ms | 156.48 req/s | 0 | 694.3 MB |
| Embedded GlassFish | 25 | 38.03 ms | 198.83 ms | 371.96 ms | 151.26 req/s | 0 | 579.1 MB |
| Spring Boot | 100 | 149.36 ms | 341.69 ms | 473.41 ms | 372.56 req/s | 25 | 543.0 MB |
| Payara Micro | 100 | 204.61 ms | 588.31 ms | 870.53 ms | 284.29 req/s | 0 | 715.7 MB |
| Embedded GlassFish | 100 | 320.12 ms | 540.00 ms | 677.23 ms | 229.28 req/s | 5 | 593.9 MB |

Interpretacion:

- Spring Boot gana el perfil local de latencia/throughput.
- Payara Micro es el Jakarta EE mas limpio en check failures.
- Embedded GlassFish queda viable, pero deja de liderar la historia.
- Los check failures de Spring Boot importan y se mencionan.

### 7. Lo que la DB explico

Usar la atribucion de `pg_stat_statements`.

Mensaje:

- La tail latency no se puede atribuir solo al runtime.
- Las queries analiticas dominan el costo.
- El tracking read era barato.

Frase recomendada:

> La pregunta dejo de ser "que runtime es mas rapido" y paso a ser "que parte del sistema esta dominando la latencia".

### 8. Railway no fue benchmark, fue portabilidad

Explicar Phase 5:

- deploy en Railway;
- PostgreSQL disposable;
- smoke de `/ready`;
- tracking read;
- k6 1 VU / 10s;
- cero check failures.

Mensaje:

> Esto prueba que el lab se puede mover fuera de mi maquina. No prueba performance de produccion.

### 9. Decision tree

Usar tabla:

| Contexto | Decision |
|---|---|
| Greenfield y equipo con experiencia Spring | Spring Boot |
| Empresa con Payara/Jakarta EE/WAR | Probar Payara Micro antes de migrar |
| Codigo Jakarta que busca runtime ejecutable liviano | Evaluar Embedded GlassFish |
| Debate de migracion por performance | Benchmark propio con workload real |
| Decision dominada por hiring/observabilidad/integraciones | Spring Boot suele reducir riesgo |

### 10. Mi conclusion

Texto recomendado:

"Si hoy arrancara un producto nuevo con un equipo que ya conoce Spring, usaria Spring Boot. No porque Jakarta EE no pueda servir esta API, sino porque la combinacion de performance local, memoria, experiencia de desarrollo, documentacion, integraciones y operacion pesa. Pero si estuviera en una organizacion con Jakarta EE, Payara o GlassFish, este experimento me haria frenar antes de proponer una reescritura. Payara Micro y Embedded GlassFish no ganan por default, pero merecen una prueba seria."

## Secciones que NO conviene agregar

- Historia larga de Java EE/Jakarta EE.
- Guerra de frameworks.
- Explicacion detallada de cada clase del repo.
- Tutorial completo de k6.
- Claims de performance de Railway.
- Conclusion universal.

## Titulos SEO posibles

- Spring Boot vs Jakarta EE: benchmark con Payara Micro y Embedded GlassFish
- Spring Boot, Payara Micro y GlassFish: benchmark enterprise en Java 21
- Benchmark Java enterprise: cuando la metodologia cambia la conclusion

## Meta description sugerida

Compare Spring Boot, Payara Micro y Embedded GlassFish con el mismo backend, PostgreSQL y k6. La primera medicion favorecia a GlassFish; la fase justa cambio la conclusion.

## Slug sugerido

`spring-boot-payara-glassfish-benchmark-java-enterprise`

## Tags sugeridos

- Java
- Spring Boot
- Jakarta EE
- Payara
- GlassFish
- PostgreSQL
- k6
- Benchmark
- Performance
- Backend

## Imagen/asset sugerido

Una imagen comparativa con tres columnas:

- Spring Boot: default pragmatico.
- Payara Micro: Jakarta EE mas limpio bajo presion.
- Embedded GlassFish: sorpresa tecnica.

Subtitulo en la imagen:

"La metodologia cambio la conclusion"

## Criterio para publicar

Publicar solo si el post:

- cita `runtime-lab-final`;
- usa Phase 4 como tabla principal;
- presenta Phase 2/3 como evolucion, no conclusion;
- menciona check failures;
- diferencia local benchmark vs Railway smoke;
- incluye limitaciones;
- evita "ganador universal".
