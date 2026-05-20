package dev.juanchi.lab.glassfish;

import jakarta.enterprise.context.ApplicationScoped;

import java.sql.DriverManager;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.Optional;

@ApplicationScoped
public class JdbcShipmentRepository implements ShipmentRepository {
  private static final String DEFAULT_URL = "jdbc:postgresql://localhost:55432/shipments";
  private static final String DEFAULT_USER = "shipments";
  private static final String DEFAULT_PASSWORD = "shipments";

  @Override
  public Optional<ShipmentDto> findByTrackingId(String trackingId) {
    loadPostgresDriver();

    var sql = """
      SELECT s.tracking_id,
             c.name AS customer_name,
             s.status,
             ss.last_event_type,
             l.code AS last_location_code,
             ss.eta_at,
             ss.delay_minutes,
             ss.is_delayed
      FROM shipment s
      JOIN customer c ON c.id = s.customer_id
      JOIN shipment_snapshot ss ON ss.shipment_id = s.id
      JOIN location l ON l.id = ss.last_location_id
      WHERE s.tracking_id = ?
      """;

    try (var connection = DriverManager.getConnection(jdbcUrl(), jdbcUser(), jdbcPassword());
         var statement = connection.prepareStatement(sql)) {
      statement.setString(1, trackingId);

      try (var resultSet = statement.executeQuery()) {
        if (!resultSet.next()) {
          return Optional.empty();
        }

        return Optional.of(mapShipment(resultSet));
      }
    } catch (SQLException exception) {
      throw new IllegalStateException("Failed to read shipment from PostgreSQL", exception);
    }
  }

  private ShipmentDto mapShipment(ResultSet rs) throws SQLException {
    return new ShipmentDto(
      rs.getString("tracking_id"),
      rs.getString("customer_name"),
      rs.getString("status"),
      rs.getString("last_event_type"),
      rs.getString("last_location_code"),
      rs.getTimestamp("eta_at").toInstant(),
      rs.getInt("delay_minutes"),
      rs.getBoolean("is_delayed")
    );
  }

  private String jdbcUrl() {
    return configValue("shipment.db.url", "SHIPMENT_DB_URL", DEFAULT_URL);
  }

  private void loadPostgresDriver() {
    try {
      Class.forName("org.postgresql.Driver");
    } catch (ClassNotFoundException exception) {
      throw new IllegalStateException("PostgreSQL JDBC driver is not available", exception);
    }
  }

  private String jdbcUser() {
    return configValue("shipment.db.user", "SHIPMENT_DB_USER", DEFAULT_USER);
  }

  private String jdbcPassword() {
    return configValue("shipment.db.password", "SHIPMENT_DB_PASSWORD", DEFAULT_PASSWORD);
  }

  private String configValue(String propertyName, String envName, String defaultValue) {
    var propertyValue = System.getProperty(propertyName);
    if (propertyValue != null && !propertyValue.isBlank()) {
      return propertyValue;
    }

    var envValue = System.getenv(envName);
    if (envValue != null && !envValue.isBlank()) {
      return envValue;
    }

    return defaultValue;
  }
}
