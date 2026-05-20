package dev.juanchi.lab.springboot;

import org.springframework.context.annotation.Profile;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.Optional;

@Repository
@Profile("!test")
public class JdbcShipmentRepository implements ShipmentRepository {
  private final JdbcTemplate jdbcTemplate;

  public JdbcShipmentRepository(JdbcTemplate jdbcTemplate) {
    this.jdbcTemplate = jdbcTemplate;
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

    var results = jdbcTemplate.query(sql, this::mapShipment, trackingId);
    return results.stream().findFirst();
  }

  private ShipmentDto mapShipment(ResultSet rs, int rowNum) throws SQLException {
    return new ShipmentDto(
      rs.getString("tracking_id"),
      rs.getString("customer_name"),
      rs.getString("status"),
      rs.getString("last_event_type"),
      rs.getString("last_location_code"),
      rs.getTimestamp("eta_at").toInstant().toString(),
      rs.getInt("delay_minutes"),
      rs.getBoolean("is_delayed")
    );
  }
}
