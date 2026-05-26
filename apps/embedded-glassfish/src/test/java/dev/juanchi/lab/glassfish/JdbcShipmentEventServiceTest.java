package dev.juanchi.lab.glassfish;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.SQLException;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

class JdbcShipmentEventServiceTest {
  private JdbcShipmentEventService service;

  @BeforeEach
  void resetDatabase() throws Exception {
    service = new JdbcShipmentEventService(new TestPostgresDataSourceProvider());
    try (var connection = TestPostgresDataSourceProvider.openConnection()) {
      execute(connection, "DROP TABLE IF EXISTS shipment_snapshot, shipment_event, shipment, route_leg, route, location, customer CASCADE");
      executeSqlFile(connection, "shared/db/migrations/V1__initial_schema.sql");
      executeSqlFile(connection, "shared/db/seed/small.sql");
    }
  }

  @Test
  void recordsShipmentEventAndUpdatesSnapshot() throws Exception {
    var result = service.recordEvent("TRK-00000001", new CreateShipmentEventRequest(
      "DELAYED",
      "BUE",
      "2026-05-23T12:30:00Z"
    ));

    assertEquals(ShipmentEventResult.Status.ACCEPTED, result.status());

    try (var connection = TestPostgresDataSourceProvider.openConnection();
         var statement = connection.prepareStatement("""
           SELECT s.status, ss.last_event_type, ss.delay_minutes, COUNT(se.id) AS event_count
           FROM shipment s
           JOIN shipment_snapshot ss ON ss.shipment_id = s.id
           JOIN shipment_event se ON se.shipment_id = s.id
           WHERE s.tracking_id = ?
             AND se.type = 'DELAYED'
           GROUP BY s.status, ss.last_event_type, ss.delay_minutes
           """)) {
      statement.setString(1, "TRK-00000001");
      try (var resultSet = statement.executeQuery()) {
        assertTrue(resultSet.next());
        assertEquals("DELAYED", resultSet.getString("status"));
        assertEquals("DELAYED", resultSet.getString("last_event_type"));
        assertEquals(1470, resultSet.getInt("delay_minutes"));
        assertEquals(1, resultSet.getInt("event_count"));
      }
    }
  }

  @Test
  void rejectsUnknownLocationCode() {
    var result = service.recordEvent("TRK-00000001", new CreateShipmentEventRequest(
      "DELAYED",
      "XXX",
      "2026-05-23T12:30:00Z"
    ));

    assertEquals(ShipmentEventResult.Status.BAD_REQUEST, result.status());
    assertEquals("locationCode does not exist", result.error());
  }

  @Test
  void rejectsInvalidOccurredAt() {
    var result = service.recordEvent("TRK-00000001", new CreateShipmentEventRequest(
      "DELAYED",
      "BUE",
      "not-an-instant"
    ));

    assertEquals(ShipmentEventResult.Status.BAD_REQUEST, result.status());
    assertEquals("occurredAt is invalid", result.error());
  }

  private static void executeSqlFile(Connection connection, String relativePath) throws Exception {
    for (var statement : Files.readString(findRepoRoot().resolve(relativePath)).split(";")) {
      if (!statement.isBlank()) {
        execute(connection, statement);
      }
    }
  }

  private static void execute(Connection connection, String sql) throws SQLException {
    try (var statement = connection.createStatement()) {
      statement.execute(sql);
    }
  }

  private static Path findRepoRoot() {
    var current = Path.of("").toAbsolutePath();
    while (current != null) {
      if (Files.exists(current.resolve("shared/db/migrations/V1__initial_schema.sql"))) {
        return current;
      }
      current = current.getParent();
    }
    throw new IllegalStateException("Could not locate enterprise-runtime-lab repo root from test working directory");
  }

  private static class TestPostgresDataSourceProvider extends PostgresDataSourceProvider {
    @Override
    Connection getConnection() throws SQLException {
      return openConnection();
    }

    static Connection openConnection() throws SQLException {
      return DriverManager.getConnection(
        System.getProperty("shipment.db.url", "jdbc:postgresql://localhost:55432/shipments"),
        System.getProperty("shipment.db.user", "shipments"),
        System.getProperty("shipment.db.password", "shipments")
      );
    }
  }
}
