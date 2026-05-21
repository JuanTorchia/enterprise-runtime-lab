package dev.juanchi.lab.springboot;

import org.springframework.context.annotation.Profile;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
@Profile("!test")
public class JdbcOperationsRepository implements OperationsRepository {
  private final JdbcTemplate jdbcTemplate;

  public JdbcOperationsRepository(JdbcTemplate jdbcTemplate) {
    this.jdbcTemplate = jdbcTemplate;
  }

  @Override
  public List<DelayedShipmentDto> findDelayedShipments(QueryWindow window) {
    var sql = """
      SELECT s.tracking_id,
             s.status,
             ss.delay_minutes,
             ss.eta_at
      FROM shipment s
      JOIN shipment_snapshot ss ON ss.shipment_id = s.id
      WHERE ss.is_delayed = true
      ORDER BY ss.delay_minutes DESC, s.tracking_id ASC
      LIMIT ? OFFSET ?
      """;

    return jdbcTemplate.query(sql, (rs, rowNum) -> new DelayedShipmentDto(
      rs.getString("tracking_id"),
      rs.getString("status"),
      rs.getInt("delay_minutes"),
      rs.getTimestamp("eta_at").toInstant().toString()
    ), window.limit(), window.offset());
  }

  @Override
  public List<RouteDelaySummaryDto> summarizeRouteDelays() {
    var sql = """
      SELECT r.code AS route_code,
             COUNT(*) FILTER (WHERE ss.is_delayed) AS delayed_shipments,
             COALESCE(SUM(CASE WHEN ss.is_delayed THEN ss.delay_minutes ELSE 0 END), 0) AS total_delay_minutes
      FROM route r
      JOIN shipment s ON s.route_id = r.id
      JOIN shipment_snapshot ss ON ss.shipment_id = s.id
      GROUP BY r.code
      ORDER BY total_delay_minutes DESC, r.code ASC
      """;

    return jdbcTemplate.query(sql, (rs, rowNum) -> new RouteDelaySummaryDto(
      rs.getString("route_code"),
      rs.getInt("delayed_shipments"),
      rs.getInt("total_delay_minutes")
    ));
  }

  @Override
  public List<CustomerVolumeSummaryDto> summarizeCustomerVolume() {
    var sql = """
      SELECT c.name AS customer_name,
             COUNT(s.id) AS shipment_count
      FROM customer c
      JOIN shipment s ON s.customer_id = c.id
      GROUP BY c.name
      ORDER BY c.name ASC
      """;

    return jdbcTemplate.query(sql, (rs, rowNum) -> new CustomerVolumeSummaryDto(
      rs.getString("customer_name"),
      rs.getInt("shipment_count")
    ));
  }
}
