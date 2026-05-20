package dev.juanchi.lab.glassfish;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.Optional;

@ApplicationScoped
public class JdbcShipmentRepository implements ShipmentRepository {
  private PostgresDataSourceProvider dataSourceProvider;

  public JdbcShipmentRepository() {
  }

  @Inject
  JdbcShipmentRepository(PostgresDataSourceProvider dataSourceProvider) {
    this.dataSourceProvider = dataSourceProvider;
  }

  @Override
  public Optional<ShipmentDto> findByTrackingId(String trackingId) {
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

    try (var connection = requireDataSourceProvider().getConnection();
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

  private PostgresDataSourceProvider requireDataSourceProvider() {
    if (dataSourceProvider == null) {
      throw new IllegalStateException("PostgresDataSourceProvider is not configured");
    }
    return dataSourceProvider;
  }
}
