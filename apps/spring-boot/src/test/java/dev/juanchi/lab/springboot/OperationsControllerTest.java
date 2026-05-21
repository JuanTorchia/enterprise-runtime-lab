package dev.juanchi.lab.springboot;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.MockMvc;

import javax.sql.DataSource;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
class OperationsControllerTest {
  private final MockMvc mvc;
  private final JdbcTemplate jdbcTemplate;
  private final DataSource dataSource;

  @Autowired
  OperationsControllerTest(MockMvc mvc, JdbcTemplate jdbcTemplate, DataSource dataSource) {
    this.mvc = mvc;
    this.jdbcTemplate = jdbcTemplate;
    this.dataSource = dataSource;
  }

  @BeforeEach
  void resetDatabase() {
    TestDatabaseSupport.resetAndSeed(jdbcTemplate, dataSource);
  }

  @Test
  void returnsDelayedShipmentsFromPostgres() throws Exception {
    mvc.perform(get("/operations/delayed-shipments"))
      .andExpect(status().isOk())
      .andExpect(jsonPath("$[0].trackingId").value("TRK-00000002"))
      .andExpect(jsonPath("$[0].status").value("DELAYED"))
      .andExpect(jsonPath("$[0].delayMinutes").value(360))
      .andExpect(jsonPath("$[0].etaAt").value("2026-05-20T18:00:00Z"));
  }

  @Test
  void limitsDelayedShipmentsFromPostgres() throws Exception {
    jdbcTemplate.update("""
      INSERT INTO shipment (id, tracking_id, customer_id, route_id, status, promised_delivery_at, created_at)
      VALUES ('30000000-0000-0000-0000-000000000004', 'TRK-00000004',
              '00000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000002',
              'DELAYED', '2026-05-21T12:00:00Z', '2026-05-20T10:00:00Z')
      """);
    jdbcTemplate.update("""
      INSERT INTO shipment_snapshot (shipment_id, last_event_type, last_location_id, eta_at, delay_minutes, is_delayed)
      VALUES ('30000000-0000-0000-0000-000000000004', 'DELAYED',
              '10000000-0000-0000-0000-000000000001', '2026-05-22T00:00:00Z', 720, true)
      """);

    mvc.perform(get("/operations/delayed-shipments?limit=1&offset=0"))
      .andExpect(status().isOk())
      .andExpect(jsonPath("$.length()").value(1))
      .andExpect(jsonPath("$[0].trackingId").value("TRK-00000004"))
      .andExpect(jsonPath("$[0].delayMinutes").value(720));
  }

  @Test
  void rejectsInvalidDelayedShipmentLimit() throws Exception {
    mvc.perform(get("/operations/delayed-shipments?limit=0"))
      .andExpect(status().isBadRequest())
      .andExpect(jsonPath("$.error").value("limit must be between 1 and 500"));
  }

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

    var eventCount = jdbcTemplate.queryForObject("""
      SELECT COUNT(*)
      FROM shipment_event se
      JOIN shipment s ON s.id = se.shipment_id
      WHERE s.tracking_id = ?
        AND se.type = ?
      """, Integer.class, "TRK-00000001", "DELAYED");

    org.assertj.core.api.Assertions.assertThat(eventCount).isEqualTo(1);
  }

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

  @Test
  void rejectsShipmentEventWithMissingLocationCode() throws Exception {
    mvc.perform(post("/shipments/TRK-00000001/events")
        .contentType("application/json")
        .content("""
          {
            "type": "DELAYED",
            "occurredAt": "2026-05-23T12:30:00Z"
          }
          """))
      .andExpect(status().isBadRequest())
      .andExpect(jsonPath("$.error").value("locationCode is required"));
  }

  @Test
  void rejectsShipmentEventWithUnknownLocationCode() throws Exception {
    mvc.perform(post("/shipments/TRK-00000001/events")
        .contentType("application/json")
        .content("""
          {
            "type": "DELAYED",
            "locationCode": "XXX",
            "occurredAt": "2026-05-23T12:30:00Z"
          }
          """))
      .andExpect(status().isBadRequest())
      .andExpect(jsonPath("$.error").value("locationCode does not exist"));
  }

  @Test
  void rejectsShipmentEventWithInvalidOccurredAt() throws Exception {
    mvc.perform(post("/shipments/TRK-00000001/events")
        .contentType("application/json")
        .content("""
          {
            "type": "DELAYED",
            "locationCode": "BUE",
            "occurredAt": "not-an-instant"
          }
          """))
      .andExpect(status().isBadRequest())
      .andExpect(jsonPath("$.error").value("occurredAt is invalid"));
  }

  @Test
  void returnsRouteDelaySummaryFromPostgres() throws Exception {
    mvc.perform(get("/operations/route-delay-summary"))
      .andExpect(status().isOk())
      .andExpect(jsonPath("$[0].routeCode").value("BUE-MVD"))
      .andExpect(jsonPath("$[0].delayedShipments").value(1))
      .andExpect(jsonPath("$[0].totalDelayMinutes").value(360))
      .andExpect(jsonPath("$[1].routeCode").value("BUE-SCL-LIM"))
      .andExpect(jsonPath("$[1].delayedShipments").value(0))
      .andExpect(jsonPath("$[1].totalDelayMinutes").value(0));
  }

  @Test
  void returnsCustomerVolumeSummaryFromPostgres() throws Exception {
    mvc.perform(get("/operations/customer-volume-summary"))
      .andExpect(status().isOk())
      .andExpect(jsonPath("$[0].customerName").value("Acme Manufacturing"))
      .andExpect(jsonPath("$[0].shipmentCount").value(1))
      .andExpect(jsonPath("$[1].customerName").value("Andes Components"))
      .andExpect(jsonPath("$[1].shipmentCount").value(1))
      .andExpect(jsonPath("$[2].customerName").value("Rio Plata Retail"))
      .andExpect(jsonPath("$[2].shipmentCount").value(1));
  }
}
