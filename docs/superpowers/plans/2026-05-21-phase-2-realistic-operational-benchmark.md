# Phase 2 Realistic Operational Benchmark Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a realistic Phase 2 benchmark with real shipment event ingestion, a mixed operational k6 scenario, repeated large-dataset runs, and reportable evidence.

**Architecture:** Add the same event-ingestion behavior to Spring Boot, Embedded GlassFish, and Payara Micro. Each runtime gets request validation, deterministic transition rules, and one JDBC transaction that inserts `shipment_event` and updates `shipment` plus `shipment_snapshot`. Benchmarking stays outside the apps through k6 scripts, PowerShell orchestration, raw JSON, and report aggregation.

**Tech Stack:** Java 25, Spring Boot 3.3, Jakarta REST/CDI, HikariCP, PostgreSQL 16, Maven, PowerShell, Dockerized k6.

---

## File Structure

- Create `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/CreateShipmentEventRequest.java`: request DTO.
- Create `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/ShipmentEventType.java`: enum and status transition rules.
- Create `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/ShipmentEventService.java`: validates input and delegates transaction.
- Create `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/ShipmentEventRepository.java`: Spring JDBC transaction implementation.
- Modify `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/ShipmentController.java`: add POST route.
- Modify `apps/spring-boot/src/test/java/dev/juanchi/lab/springboot/OperationsControllerTest.java`: add DB-backed ingestion tests.
- Create matching DTO, enum, service, and repository files under:
  - `apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/`
  - `apps/payara-micro/src/main/java/dev/juanchi/lab/payara/`
- Modify `apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/ShipmentResource.java`: add POST route.
- Modify `apps/payara-micro/src/main/java/dev/juanchi/lab/payara/ShipmentResource.java`: add POST route.
- Modify resource tests for Embedded GlassFish and Payara Micro.
- Create `shared/benchmark/k6/realistic-operational-day.js`: mixed read/write workload.
- Modify `scripts/run-k6.ps1`: add `realistic-operational-day` to `ValidateSet`.
- Create `scripts/run-runtime-k6-repetitions.ps1`: run three measured k6 repetitions per runtime.
- Modify `shared/api-contract/openapi.yaml`: document event request and responses.
- Modify `shared/api-contract/requests.http`: add event ingestion sample.
- Modify `shared/report/2026-05-runtime-lab-report.md`: add Phase 2 section and final measured results.

## Shared Event Semantics

All runtimes must implement these exact rules:

```java
enum ShipmentEventType {
  RECEIVED,
  LOADED,
  DEPARTED,
  ARRIVED,
  CUSTOMS_HOLD,
  DELAYED,
  DELIVERED
}
```

Status mapping:

```java
private String nextStatus(ShipmentEventType type) {
  return switch (type) {
    case RECEIVED -> "CREATED";
    case LOADED, DEPARTED, ARRIVED -> "IN_TRANSIT";
    case CUSTOMS_HOLD -> "CUSTOMS_HOLD";
    case DELAYED -> "DELAYED";
    case DELIVERED -> "DELIVERED";
  };
}
```

Delay rules:

```java
private int delayMinutes(ShipmentEventType type, Instant promisedDeliveryAt, Instant occurredAt) {
  if (type != ShipmentEventType.CUSTOMS_HOLD && type != ShipmentEventType.DELAYED) {
    return 0;
  }

  if (occurredAt.isAfter(promisedDeliveryAt)) {
    return Math.toIntExact(Duration.between(promisedDeliveryAt, occurredAt).toMinutes());
  }

  return 60;
}
```

ETA rule:

```java
Instant etaAt = occurredAt.plus(Duration.ofMinutes(delayMinutes));
```

Error response body for invalid requests:

```json
{ "error": "type is required" }
```

Use these messages exactly:

- `type is required`
- `locationCode is required`
- `occurredAt is required`
- `type is invalid`
- `occurredAt is invalid`
- `locationCode does not exist`

---

### Task 1: Spring Boot Event Ingestion Tests

**Files:**
- Modify: `apps/spring-boot/src/test/java/dev/juanchi/lab/springboot/OperationsControllerTest.java`

- [ ] **Step 1: Add failing test for successful event ingestion**

Add this test method to `OperationsControllerTest`:

```java
@Test
void acceptsShipmentEventAndUpdatesSnapshot() throws Exception {
  mvc.perform(post("/shipments/TRK-00000001/events")
      .contentType("application/json")
      .content("""
        {
          "type": "DELAYED",
          "locationCode": "BUE",
          "occurredAt": "2026-05-23T12:30:00Z"
        }
        """))
    .andExpect(status().isAccepted());

  mvc.perform(get("/shipments/TRK-00000001"))
    .andExpect(status().isOk())
    .andExpect(jsonPath("$.status").value("DELAYED"))
    .andExpect(jsonPath("$.lastEventType").value("DELAYED"))
    .andExpect(jsonPath("$.lastLocationCode").value("BUE"))
    .andExpect(jsonPath("$.delayMinutes").value(1470))
    .andExpect(jsonPath("$.delayed").value(true));
}
```

Also add imports:

```java
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
```

- [ ] **Step 2: Add failing tests for 404 and 400**

Add these methods:

```java
@Test
void returnsNotFoundForEventOnMissingShipment() throws Exception {
  mvc.perform(post("/shipments/TRK-404/events")
      .contentType("application/json")
      .content("""
        {
          "type": "DELAYED",
          "locationCode": "BUE",
          "occurredAt": "2026-05-23T12:30:00Z"
        }
        """))
    .andExpect(status().isNotFound());
}

@Test
void rejectsInvalidShipmentEventPayload() throws Exception {
  mvc.perform(post("/shipments/TRK-00000001/events")
      .contentType("application/json")
      .content("""
        {
          "type": "UNKNOWN",
          "locationCode": "BUE",
          "occurredAt": "2026-05-23T12:30:00Z"
        }
        """))
    .andExpect(status().isBadRequest())
    .andExpect(jsonPath("$.error").value("type is invalid"));
}
```

- [ ] **Step 3: Run tests and verify failure**

Run:

```powershell
mvn -q -pl apps/spring-boot test
```

Expected: fail because `POST /shipments/{trackingId}/events` is not implemented.

- [ ] **Step 4: Commit tests**

```powershell
git add apps/spring-boot/src/test/java/dev/juanchi/lab/springboot/OperationsControllerTest.java
git commit -m "test: define spring event ingestion contract"
```

---

### Task 2: Spring Boot Event Ingestion Implementation

**Files:**
- Create: `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/CreateShipmentEventRequest.java`
- Create: `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/ShipmentEventType.java`
- Create: `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/ShipmentEventResult.java`
- Create: `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/ShipmentEventService.java`
- Create: `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/ShipmentEventRepository.java`
- Modify: `apps/spring-boot/src/main/java/dev/juanchi/lab/springboot/ShipmentController.java`

- [ ] **Step 1: Create request DTO**

```java
package dev.juanchi.lab.springboot;

public record CreateShipmentEventRequest(
  String type,
  String locationCode,
  String occurredAt
) {
}
```

- [ ] **Step 2: Create event type enum**

```java
package dev.juanchi.lab.springboot;

public enum ShipmentEventType {
  RECEIVED,
  LOADED,
  DEPARTED,
  ARRIVED,
  CUSTOMS_HOLD,
  DELAYED,
  DELIVERED
}
```

- [ ] **Step 3: Create result type**

```java
package dev.juanchi.lab.springboot;

public record ShipmentEventResult(Status status, String error) {
  public enum Status {
    ACCEPTED,
    NOT_FOUND,
    BAD_REQUEST
  }

  public static ShipmentEventResult accepted() {
    return new ShipmentEventResult(Status.ACCEPTED, null);
  }

  public static ShipmentEventResult notFound() {
    return new ShipmentEventResult(Status.NOT_FOUND, null);
  }

  public static ShipmentEventResult badRequest(String error) {
    return new ShipmentEventResult(Status.BAD_REQUEST, error);
  }
}
```

- [ ] **Step 4: Create service**

```java
package dev.juanchi.lab.springboot;

import java.time.Instant;
import java.time.format.DateTimeParseException;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;

@Service
public class ShipmentEventService {
  private final ShipmentEventRepository repository;

  public ShipmentEventService(ShipmentEventRepository repository) {
    this.repository = repository;
  }

  public ShipmentEventResult recordEvent(String trackingId, CreateShipmentEventRequest request) {
    if (request == null || !StringUtils.hasText(request.type())) {
      return ShipmentEventResult.badRequest("type is required");
    }
    if (!StringUtils.hasText(request.locationCode())) {
      return ShipmentEventResult.badRequest("locationCode is required");
    }
    if (!StringUtils.hasText(request.occurredAt())) {
      return ShipmentEventResult.badRequest("occurredAt is required");
    }

    ShipmentEventType type;
    try {
      type = ShipmentEventType.valueOf(request.type());
    } catch (IllegalArgumentException exception) {
      return ShipmentEventResult.badRequest("type is invalid");
    }

    Instant occurredAt;
    try {
      occurredAt = Instant.parse(request.occurredAt());
    } catch (DateTimeParseException exception) {
      return ShipmentEventResult.badRequest("occurredAt is invalid");
    }

    return repository.recordEvent(trackingId, type, request.locationCode(), occurredAt);
  }
}
```

- [ ] **Step 5: Create repository**

```java
package dev.juanchi.lab.springboot;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

@Repository
public class ShipmentEventRepository {
  private final JdbcTemplate jdbcTemplate;

  public ShipmentEventRepository(JdbcTemplate jdbcTemplate) {
    this.jdbcTemplate = jdbcTemplate;
  }

  @Transactional
  public ShipmentEventResult recordEvent(String trackingId, ShipmentEventType type, String locationCode, Instant occurredAt) {
    var shipmentRows = jdbcTemplate.query("""
      SELECT id, promised_delivery_at
      FROM shipment
      WHERE tracking_id = ?
      """, (rs, rowNum) -> new ShipmentRow(
        (UUID) rs.getObject("id"),
        rs.getTimestamp("promised_delivery_at").toInstant()
      ), trackingId);

    if (shipmentRows.isEmpty()) {
      return ShipmentEventResult.notFound();
    }

    var locationRows = jdbcTemplate.query("""
      SELECT id
      FROM location
      WHERE code = ?
      """, (rs, rowNum) -> (UUID) rs.getObject("id"), locationCode);

    if (locationRows.isEmpty()) {
      return ShipmentEventResult.badRequest("locationCode does not exist");
    }

    var shipment = shipmentRows.getFirst();
    var locationId = locationRows.getFirst();
    var delayMinutes = delayMinutes(type, shipment.promisedDeliveryAt(), occurredAt);
    var status = nextStatus(type);
    var etaAt = occurredAt.plus(Duration.ofMinutes(delayMinutes));
    var delayed = delayMinutes > 0;

    jdbcTemplate.update("""
      INSERT INTO shipment_event (shipment_id, type, location_id, occurred_at)
      VALUES (?, ?, ?, ?)
      """, shipment.id(), type.name(), locationId, Timestamp.from(occurredAt));

    jdbcTemplate.update("""
      UPDATE shipment
      SET status = ?
      WHERE id = ?
      """, status, shipment.id());

    jdbcTemplate.update("""
      UPDATE shipment_snapshot
      SET last_event_type = ?,
          last_location_id = ?,
          eta_at = ?,
          delay_minutes = ?,
          is_delayed = ?,
          updated_at = now()
      WHERE shipment_id = ?
      """, type.name(), locationId, Timestamp.from(etaAt), delayMinutes, delayed, shipment.id());

    return ShipmentEventResult.accepted();
  }

  private String nextStatus(ShipmentEventType type) {
    return switch (type) {
      case RECEIVED -> "CREATED";
      case LOADED, DEPARTED, ARRIVED -> "IN_TRANSIT";
      case CUSTOMS_HOLD -> "CUSTOMS_HOLD";
      case DELAYED -> "DELAYED";
      case DELIVERED -> "DELIVERED";
    };
  }

  private int delayMinutes(ShipmentEventType type, Instant promisedDeliveryAt, Instant occurredAt) {
    if (type != ShipmentEventType.CUSTOMS_HOLD && type != ShipmentEventType.DELAYED) {
      return 0;
    }
    if (occurredAt.isAfter(promisedDeliveryAt)) {
      return Math.toIntExact(Duration.between(promisedDeliveryAt, occurredAt).toMinutes());
    }
    return 60;
  }

  private record ShipmentRow(UUID id, Instant promisedDeliveryAt) {
  }
}
```

- [ ] **Step 6: Add controller route**

Modify constructor and field:

```java
private final ShipmentEventService shipmentEventService;

public ShipmentController(
  ShipmentService service,
  OperationsRepository operationsRepository,
  ShipmentEventService shipmentEventService
) {
  this.service = service;
  this.operationsRepository = operationsRepository;
  this.shipmentEventService = shipmentEventService;
}
```

Add route:

```java
@PostMapping("/shipments/{trackingId}/events")
ResponseEntity<?> recordEvent(
  @PathVariable("trackingId") String trackingId,
  @RequestBody(required = false) CreateShipmentEventRequest request
) {
  var result = shipmentEventService.recordEvent(trackingId, request);
  return switch (result.status()) {
    case ACCEPTED -> ResponseEntity.accepted().build();
    case NOT_FOUND -> ResponseEntity.notFound().build();
    case BAD_REQUEST -> ResponseEntity.badRequest().body(Map.of("error", result.error()));
  };
}
```

Add imports:

```java
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
```

- [ ] **Step 7: Run Spring tests**

```powershell
mvn -q -pl apps/spring-boot test
```

Expected: pass.

- [ ] **Step 8: Commit Spring implementation**

```powershell
git add apps/spring-boot/src/main/java/dev/juanchi/lab/springboot apps/spring-boot/src/test/java/dev/juanchi/lab/springboot/OperationsControllerTest.java
git commit -m "feat: implement spring event ingestion"
```

---

### Task 3: Jakarta Event Ingestion Unit Contract

**Files:**
- Modify: `apps/embedded-glassfish/src/test/java/dev/juanchi/lab/glassfish/ShipmentResourceTest.java`
- Modify: `apps/payara-micro/src/test/java/dev/juanchi/lab/payara/ShipmentResourceTest.java`

- [ ] **Step 1: Add Embedded GlassFish tests**

Add tests:

```java
@Test
void acceptsShipmentEventFromEventService() {
  var resource = new ShipmentResource(
    trackingId -> Optional.empty(),
    new StaticOperationsRepository(),
    (trackingId, request) -> ShipmentEventResult.accepted()
  );

  var response = resource.recordEvent("TRK-00000001", new CreateShipmentEventRequest(
    "DELAYED",
    "BUE",
    "2026-05-23T12:30:00Z"
  ));

  assertEquals(202, response.getStatus());
}

@Test
void mapsInvalidShipmentEventToBadRequest() {
  var resource = new ShipmentResource(
    trackingId -> Optional.empty(),
    new StaticOperationsRepository(),
    (trackingId, request) -> ShipmentEventResult.badRequest("type is invalid")
  );

  var response = resource.recordEvent("TRK-00000001", new CreateShipmentEventRequest(
    "UNKNOWN",
    "BUE",
    "2026-05-23T12:30:00Z"
  ));

  assertEquals(400, response.getStatus());
}
```

- [ ] **Step 2: Add Payara Micro tests**

Add the same two tests to `apps/payara-micro/src/test/java/dev/juanchi/lab/payara/ShipmentResourceTest.java`, using package `dev.juanchi.lab.payara`.

- [ ] **Step 3: Run Jakarta module tests and verify failure**

```powershell
mvn -q -pl apps/embedded-glassfish,apps/payara-micro test
```

Expected: fail because event service types and resource route do not exist.

- [ ] **Step 4: Commit Jakarta contract tests**

```powershell
git add apps/embedded-glassfish/src/test/java/dev/juanchi/lab/glassfish/ShipmentResourceTest.java apps/payara-micro/src/test/java/dev/juanchi/lab/payara/ShipmentResourceTest.java
git commit -m "test: define jakarta event ingestion contract"
```

---

### Task 4: Embedded GlassFish Event Ingestion Implementation

**Files:**
- Create: `apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/CreateShipmentEventRequest.java`
- Create: `apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/ShipmentEventType.java`
- Create: `apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/ShipmentEventResult.java`
- Create: `apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/ShipmentEventService.java`
- Create: `apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/JdbcShipmentEventService.java`
- Modify: `apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish/ShipmentResource.java`

- [ ] **Step 1: Create DTO, enum, and result**

Use the same Java definitions from Task 2, changing only the package:

```java
package dev.juanchi.lab.glassfish;
```

Create `ShipmentEventService` as an interface:

```java
package dev.juanchi.lab.glassfish;

public interface ShipmentEventService {
  ShipmentEventResult recordEvent(String trackingId, CreateShipmentEventRequest request);
}
```

- [ ] **Step 2: Create JDBC service**

Create `JdbcShipmentEventService` using explicit JDBC transaction handling:

```java
package dev.juanchi.lab.glassfish;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.format.DateTimeParseException;
import java.util.Map;
import java.util.UUID;

@ApplicationScoped
public class JdbcShipmentEventService implements ShipmentEventService {
  private PostgresDataSourceProvider dataSourceProvider;

  public JdbcShipmentEventService() {
  }

  @Inject
  JdbcShipmentEventService(PostgresDataSourceProvider dataSourceProvider) {
    this.dataSourceProvider = dataSourceProvider;
  }

  @Override
  public ShipmentEventResult recordEvent(String trackingId, CreateShipmentEventRequest request) {
    var validation = validate(request);
    if (validation != null) {
      return validation;
    }

    var type = ShipmentEventType.valueOf(request.type());
    var occurredAt = Instant.parse(request.occurredAt());

    try (var connection = dataSourceProvider.getConnection()) {
      connection.setAutoCommit(false);
      try {
        var shipment = findShipment(connection, trackingId);
        if (shipment == null) {
          connection.rollback();
          return ShipmentEventResult.notFound();
        }
        var locationId = findLocation(connection, request.locationCode());
        if (locationId == null) {
          connection.rollback();
          return ShipmentEventResult.badRequest("locationCode does not exist");
        }

        var delayMinutes = delayMinutes(type, shipment.promisedDeliveryAt(), occurredAt);
        var etaAt = occurredAt.plus(Duration.ofMinutes(delayMinutes));
        insertEvent(connection, shipment.id(), type, locationId, occurredAt);
        updateShipment(connection, shipment.id(), nextStatus(type));
        updateSnapshot(connection, shipment.id(), type, locationId, etaAt, delayMinutes);
        connection.commit();
        return ShipmentEventResult.accepted();
      } catch (SQLException exception) {
        connection.rollback();
        throw exception;
      } finally {
        connection.setAutoCommit(true);
      }
    } catch (SQLException exception) {
      throw new IllegalStateException("Failed to record shipment event", exception);
    }
  }
}
```

Complete this file with private methods `validate`, `findShipment`, `findLocation`, `insertEvent`, `updateShipment`, `updateSnapshot`, `nextStatus`, and `delayMinutes` using the SQL from Task 2 and JDBC `PreparedStatement`. The method signatures must be:

```java
private ShipmentEventResult validate(CreateShipmentEventRequest request)
private ShipmentRow findShipment(Connection connection, String trackingId) throws SQLException
private UUID findLocation(Connection connection, String locationCode) throws SQLException
private void insertEvent(Connection connection, UUID shipmentId, ShipmentEventType type, UUID locationId, Instant occurredAt) throws SQLException
private void updateShipment(Connection connection, UUID shipmentId, String status) throws SQLException
private void updateSnapshot(Connection connection, UUID shipmentId, ShipmentEventType type, UUID locationId, Instant etaAt, int delayMinutes) throws SQLException
private String nextStatus(ShipmentEventType type)
private int delayMinutes(ShipmentEventType type, Instant promisedDeliveryAt, Instant occurredAt)
private record ShipmentRow(UUID id, Instant promisedDeliveryAt) {}
```

- [ ] **Step 3: Add resource route and constructor**

Modify `ShipmentResource` fields and constructors:

```java
private final ShipmentEventService shipmentEventService;

public ShipmentResource() {
  this.repository = null;
  this.operationsRepository = null;
  this.shipmentEventService = null;
}

@Inject
public ShipmentResource(
  ShipmentRepository repository,
  OperationsRepository operationsRepository,
  ShipmentEventService shipmentEventService
) {
  this.repository = repository;
  this.operationsRepository = operationsRepository;
  this.shipmentEventService = shipmentEventService;
}

ShipmentResource(ShipmentRepository repository, OperationsRepository operationsRepository, ShipmentEventService shipmentEventService) {
  this.repository = repository;
  this.operationsRepository = operationsRepository;
  this.shipmentEventService = shipmentEventService;
}
```

Add route:

```java
@POST
@Path("shipments/{trackingId}/events")
public Response recordEvent(@PathParam("trackingId") String trackingId, CreateShipmentEventRequest request) {
  var result = requireShipmentEventService().recordEvent(trackingId, request);
  return switch (result.status()) {
    case ACCEPTED -> Response.accepted().build();
    case NOT_FOUND -> Response.status(Response.Status.NOT_FOUND).build();
    case BAD_REQUEST -> Response.status(Response.Status.BAD_REQUEST).entity(Map.of("error", result.error())).build();
  };
}
```

Add imports:

```java
import jakarta.ws.rs.POST;
import java.sql.Connection;
```

Add helper:

```java
private ShipmentEventService requireShipmentEventService() {
  if (shipmentEventService == null) {
    throw new IllegalStateException("ShipmentEventService is not configured");
  }
  return shipmentEventService;
}
```

- [ ] **Step 4: Run Embedded GlassFish tests**

```powershell
mvn -q -pl apps/embedded-glassfish test
```

Expected: pass.

- [ ] **Step 5: Commit Embedded GlassFish implementation**

```powershell
git add apps/embedded-glassfish/src/main/java/dev/juanchi/lab/glassfish apps/embedded-glassfish/src/test/java/dev/juanchi/lab/glassfish/ShipmentResourceTest.java
git commit -m "feat: implement glassfish event ingestion"
```

---

### Task 5: Payara Micro Event Ingestion Implementation

**Files:**
- Create matching event files under `apps/payara-micro/src/main/java/dev/juanchi/lab/payara/`
- Modify: `apps/payara-micro/src/main/java/dev/juanchi/lab/payara/ShipmentResource.java`
- Modify: `apps/payara-micro/src/test/java/dev/juanchi/lab/payara/ShipmentResourceTest.java`

- [ ] **Step 1: Port the Embedded GlassFish implementation to Payara**

Use the same code from Task 4, changing only package declarations:

```java
package dev.juanchi.lab.payara;
```

The Payara files must be:

```text
CreateShipmentEventRequest.java
ShipmentEventType.java
ShipmentEventResult.java
ShipmentEventService.java
JdbcShipmentEventService.java
```

- [ ] **Step 2: Add Payara resource route**

Apply the same `ShipmentResource` field, constructor, route, and helper changes from Task 4 to:

```text
apps/payara-micro/src/main/java/dev/juanchi/lab/payara/ShipmentResource.java
```

- [ ] **Step 3: Run Payara tests**

```powershell
mvn -q -pl apps/payara-micro test
```

Expected: pass.

- [ ] **Step 4: Commit Payara implementation**

```powershell
git add apps/payara-micro/src/main/java/dev/juanchi/lab/payara apps/payara-micro/src/test/java/dev/juanchi/lab/payara/ShipmentResourceTest.java
git commit -m "feat: implement payara event ingestion"
```

---

### Task 6: API Contract and Smoke Requests

**Files:**
- Modify: `shared/api-contract/openapi.yaml`
- Modify: `shared/api-contract/requests.http`

- [ ] **Step 1: Update OpenAPI event endpoint**

Ensure `/shipments/{trackingId}/events` documents:

```yaml
      responses:
        "202":
          description: Event accepted
        "400":
          description: Invalid event payload
        "404":
          description: Shipment not found
```

Ensure `CreateShipmentEventRequest` has:

```yaml
    CreateShipmentEventRequest:
      type: object
      required: [type, locationCode, occurredAt]
      properties:
        type:
          type: string
          enum: [RECEIVED, LOADED, DEPARTED, ARRIVED, CUSTOMS_HOLD, DELAYED, DELIVERED]
        locationCode:
          type: string
        occurredAt:
          type: string
          format: date-time
```

- [ ] **Step 2: Add request sample**

Append to `shared/api-contract/requests.http`:

```http
###

POST http://localhost:8080/shipments/TRK-00000001/events
Content-Type: application/json

{
  "type": "DELAYED",
  "locationCode": "BUE",
  "occurredAt": "2026-05-23T12:30:00Z"
}
```

- [ ] **Step 3: Run all tests**

```powershell
mvn -q test
```

Expected: pass.

- [ ] **Step 4: Commit API contract**

```powershell
git add shared/api-contract/openapi.yaml shared/api-contract/requests.http
git commit -m "docs: update event ingestion api contract"
```

---

### Task 7: Realistic k6 Scenario

**Files:**
- Create: `shared/benchmark/k6/realistic-operational-day.js`
- Modify: `scripts/run-k6.ps1`

- [ ] **Step 1: Create k6 scenario**

```javascript
import http from "k6/http";
import { check, sleep } from "k6";

export const options = {
  vus: Number(__ENV.VUS || "10"),
  duration: __ENV.DURATION || "30s",
  summaryTrendStats: ["avg", "min", "med", "max", "p(90)", "p(95)", "p(99)"],
  thresholds: {
    http_req_failed: ["rate<0.05"],
    http_req_duration: ["p(95)<1000"],
  },
};

const baseUrl = __ENV.BASE_URL || "http://localhost:8080";
const operationsLimit = __ENV.OPERATIONS_LIMIT || "100";
const ids = Array.from({ length: 100 }, (_, index) => `TRK-${String(index + 1).padStart(8, "0")}`);
const locations = ["BUE", "SCL", "LIM", "MVD", "GRU", "BOG", "UIO", "ASU"];
const eventTypes = ["DEPARTED", "ARRIVED", "DELAYED", "CUSTOMS_HOLD", "DELIVERED"];

http.setResponseCallback(http.expectedStatuses({ min: 200, max: 399 }, 404));

export default function () {
  const roll = Math.random();
  const id = ids[Math.floor(Math.random() * ids.length)];
  let response;

  if (roll < 0.7) {
    response = http.get(`${baseUrl}/shipments/${id}`);
  } else if (roll < 0.8) {
    response = http.get(`${baseUrl}/operations/delayed-shipments?limit=${operationsLimit}&offset=0`);
  } else if (roll < 0.85) {
    response = http.get(`${baseUrl}/operations/route-delay-summary`);
  } else if (roll < 0.9) {
    response = http.get(`${baseUrl}/operations/customer-volume-summary`);
  } else {
    const body = JSON.stringify({
      type: eventTypes[Math.floor(Math.random() * eventTypes.length)],
      locationCode: locations[Math.floor(Math.random() * locations.length)],
      occurredAt: new Date().toISOString(),
    });
    response = http.post(`${baseUrl}/shipments/${id}/events`, body, {
      headers: { "Content-Type": "application/json" },
    });
  }

  check(response, {
    "response is acceptable": (r) => r.status >= 200 && r.status < 400,
  });
  sleep(0.1);
}
```

- [ ] **Step 2: Add scenario to runner**

In `scripts/run-k6.ps1`, update `ValidateSet`:

```powershell
[ValidateSet("read-tracking", "event-ingestion", "mixed-operational-day", "bounded-operational-day", "realistic-operational-day")]
```

- [ ] **Step 3: Run script syntax smoke with Spring Boot running**

After starting Spring Boot on port `18080`, run:

```powershell
.\scripts\run-k6.ps1 -Scenario realistic-operational-day -BaseUrl http://host.docker.internal:18080 -SummaryPath shared\report\raw\smoke-realistic-operational-day.json -UseDocker
```

Expected: k6 exits `0`, error rate below threshold.

- [ ] **Step 4: Remove smoke raw file**

```powershell
Remove-Item -LiteralPath shared\report\raw\smoke-realistic-operational-day.json
```

- [ ] **Step 5: Commit k6 scenario**

```powershell
git add shared/benchmark/k6/realistic-operational-day.js scripts/run-k6.ps1
git commit -m "feat: add realistic operational k6 scenario"
```

---

### Task 8: Repetition Runner and Observability Capture

**Files:**
- Create: `scripts/run-runtime-k6-repetitions.ps1`
- Create: `scripts/capture-postgres-stats.ps1`

- [ ] **Step 1: Create repetition runner**

```powershell
param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro")]
  [string]$Runtime,
  [int]$Port,
  [string]$Scenario = "realistic-operational-day",
  [int]$Runs = 3,
  [string]$Dataset = "large"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot

for ($run = 1; $run -le $Runs; $run++) {
  & "$PSScriptRoot\init-db.ps1" -Dataset $Dataset
  if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
  }

  $summaryPath = Join-Path $root "shared\report\raw\2026-05-21-$Runtime-$Dataset-$Scenario-run-$run.json"
  & "$PSScriptRoot\run-k6.ps1" `
    -Scenario $Scenario `
    -BaseUrl "http://host.docker.internal:$Port" `
    -SummaryPath $summaryPath `
    -OperationsLimit 100 `
    -UseDocker

  if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
  }
}
```

- [ ] **Step 2: Create PostgreSQL stats capture**

```powershell
param(
  [string]$OutputPath = "shared\report\raw\postgres-query-stats.txt"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$fullOutputPath = Join-Path $root $OutputPath
$outputDirectory = Split-Path -Parent $fullOutputPath
New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null

docker compose exec -T postgres psql -U shipments -d shipments -c @"
SELECT query,
       calls,
       round(total_exec_time::numeric, 2) AS total_exec_time_ms,
       round(mean_exec_time::numeric, 2) AS mean_exec_time_ms,
       rows
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 20;
"@ | Set-Content -Path $fullOutputPath
```

- [ ] **Step 3: If pg_stat_statements is unavailable, document fallback**

Run:

```powershell
.\scripts\capture-postgres-stats.ps1 -OutputPath shared\report\raw\postgres-query-stats-smoke.txt
```

Expected if unavailable: PostgreSQL reports missing relation or extension. In that case, keep the script and record in the report that DB query stats require enabling `pg_stat_statements` in Docker config.

- [ ] **Step 4: Commit scripts**

```powershell
git add scripts/run-runtime-k6-repetitions.ps1 scripts/capture-postgres-stats.ps1
git commit -m "feat: add repeated benchmark runners"
```

---

### Task 9: Full Phase 2 Benchmark Execution

**Files:**
- Raw outputs under `shared/report/raw/`

- [ ] **Step 1: Verify full tests**

```powershell
mvn -q test
```

Expected: pass.

- [ ] **Step 2: Prepare packaged runtimes**

```powershell
.\scripts\prepare-runtimes.ps1
```

Expected: exits `0`.

- [ ] **Step 3: Run Spring Boot repetitions**

Start packaged Spring Boot on port `18080`:

```powershell
.\scripts\run-packaged-app.ps1 -Runtime spring-boot -Port 18080
```

In another shell:

```powershell
.\scripts\run-runtime-k6-repetitions.ps1 -Runtime spring-boot -Port 18080 -Scenario realistic-operational-day -Runs 3 -Dataset large
```

Expected: three raw JSON files for Spring Boot.

- [ ] **Step 4: Run Embedded GlassFish repetitions**

Start packaged Embedded GlassFish on port `18081`:

```powershell
.\scripts\run-packaged-app.ps1 -Runtime embedded-glassfish -Port 18081
```

In another shell:

```powershell
.\scripts\run-runtime-k6-repetitions.ps1 -Runtime embedded-glassfish -Port 18081 -Scenario realistic-operational-day -Runs 3 -Dataset large
```

Expected: three raw JSON files for Embedded GlassFish.

- [ ] **Step 5: Run Payara Micro repetitions**

Start packaged Payara Micro on port `18082`:

```powershell
.\scripts\run-packaged-app.ps1 -Runtime payara-micro -Port 18082
```

In another shell:

```powershell
.\scripts\run-runtime-k6-repetitions.ps1 -Runtime payara-micro -Port 18082 -Scenario realistic-operational-day -Runs 3 -Dataset large
```

Expected: three raw JSON files for Payara Micro.

- [ ] **Step 6: Commit raw benchmark outputs**

```powershell
git add shared/report/raw/*realistic-operational-day-run-*.json
git commit -m "test: record phase 2 benchmark runs"
```

---

### Task 10: Aggregate Results and Update Report

**Files:**
- Create: `scripts/summarize-k6-results.ps1`
- Modify: `shared/report/2026-05-runtime-lab-report.md`

- [ ] **Step 1: Create summarizer**

```powershell
param(
  [string]$Pattern = "shared\report\raw\2026-05-21-*-large-realistic-operational-day-run-*.json"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$files = Get-ChildItem -Path (Join-Path $root $Pattern)

$rows = foreach ($file in $files) {
  $json = Get-Content -Raw $file.FullName | ConvertFrom-Json
  $name = $file.BaseName
  [pscustomobject]@{
    file = $file.Name
    p50 = [math]::Round($json.metrics.http_req_duration.med, 2)
    p95 = [math]::Round($json.metrics.http_req_duration.'p(95)', 2)
    p99 = [math]::Round($json.metrics.http_req_duration.'p(99)', 2)
    rps = [math]::Round($json.metrics.http_reqs.rate, 2)
    errorRate = [math]::Round($json.metrics.http_req_failed.rate * 100, 2)
  }
}

$rows | Format-Table -AutoSize
```

- [ ] **Step 2: Run summarizer**

```powershell
.\scripts\summarize-k6-results.ps1
```

Expected: table with nine rows.

- [ ] **Step 3: Update report**

Add a Phase 2 section to `shared/report/2026-05-runtime-lab-report.md` containing:

```markdown
## Phase 2 Realistic Operational Benchmark

Scenario: `realistic-operational-day`

Traffic mix:

- 70% tracking reads
- 10% delayed shipments, bounded to 100 rows
- 5% route delay summary
- 5% customer volume summary
- 10% event ingestion writes

Each runtime was measured with three large-dataset runs. Ranking is based on median behavior across runs, not a single run.
```

Add tables for individual runs and aggregate median p95/p99/throughput. Use the exact values printed by `scripts/summarize-k6-results.ps1`.

- [ ] **Step 4: Run final verification**

```powershell
mvn -q test
git diff --check
```

Expected: both pass.

- [ ] **Step 5: Commit report and summarizer**

```powershell
git add scripts/summarize-k6-results.ps1 shared/report/2026-05-runtime-lab-report.md
git commit -m "docs: report phase 2 benchmark results"
```

---

## Self-Review

Spec coverage:

- Real event ingestion: Tasks 1-6.
- Same behavior across three runtimes: Tasks 2, 4, 5.
- Realistic k6 workload: Task 7.
- Three runs per runtime: Tasks 8 and 9.
- Minimal observability: Task 8.
- Report updates: Task 10.

Scope check:

- The plan intentionally does not add Kafka, Kubernetes, cloud deployment, distributed tracing, native image, or runtime-specific tuning.
- The plan keeps the first measured Phase 2 workload at 10 VUs for comparability with Phase 1.

Type consistency:

- Request type is `CreateShipmentEventRequest` in all runtimes.
- Result type is `ShipmentEventResult` in all runtimes.
- Scenario name is consistently `realistic-operational-day`.

