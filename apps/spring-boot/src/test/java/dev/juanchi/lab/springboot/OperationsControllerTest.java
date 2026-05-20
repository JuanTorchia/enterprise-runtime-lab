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
