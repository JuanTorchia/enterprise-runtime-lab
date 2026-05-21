package dev.juanchi.lab.glassfish;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;

import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.ArrayList;
import java.util.List;

@ApplicationScoped
public class JdbcOperationsRepository implements OperationsRepository {
  private PostgresDataSourceProvider dataSourceProvider;

  public JdbcOperationsRepository() {
  }

  @Inject
  JdbcOperationsRepository(PostgresDataSourceProvider dataSourceProvider) {
    this.dataSourceProvider = dataSourceProvider;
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

    try (var connection = requireDataSourceProvider().getConnection();
         var statement = connection.prepareStatement(sql)) {
      statement.setInt(1, window.limit());
      statement.setInt(2, window.offset());
      try (var resultSet = statement.executeQuery()) {
        var rows = new ArrayList<DelayedShipmentDto>();
        while (resultSet.next()) {
          rows.add(new DelayedShipmentDto(
            resultSet.getString("tracking_id"),
            resultSet.getString("status"),
            resultSet.getInt("delay_minutes"),
            resultSet.getTimestamp("eta_at").toInstant().toString()
          ));
        }
        return rows;
      }
    } catch (SQLException exception) {
      throw new IllegalStateException("Failed to read operations data from PostgreSQL", exception);
    }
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

    return query(sql, resultSet -> new RouteDelaySummaryDto(
      resultSet.getString("route_code"),
      resultSet.getInt("delayed_shipments"),
      resultSet.getInt("total_delay_minutes")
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

    return query(sql, resultSet -> new CustomerVolumeSummaryDto(
      resultSet.getString("customer_name"),
      resultSet.getInt("shipment_count")
    ));
  }

  private <T> List<T> query(String sql, RowMapper<T> mapper) {
    try (var connection = requireDataSourceProvider().getConnection();
         var statement = connection.prepareStatement(sql);
         var resultSet = statement.executeQuery()) {
      var rows = new ArrayList<T>();
      while (resultSet.next()) {
        rows.add(mapper.map(resultSet));
      }
      return rows;
    } catch (SQLException exception) {
      throw new IllegalStateException("Failed to read operations data from PostgreSQL", exception);
    }
  }

  private PostgresDataSourceProvider requireDataSourceProvider() {
    if (dataSourceProvider == null) {
      throw new IllegalStateException("PostgresDataSourceProvider is not configured");
    }
    return dataSourceProvider;
  }

  @FunctionalInterface
  private interface RowMapper<T> {
    T map(ResultSet resultSet) throws SQLException;
  }
}
