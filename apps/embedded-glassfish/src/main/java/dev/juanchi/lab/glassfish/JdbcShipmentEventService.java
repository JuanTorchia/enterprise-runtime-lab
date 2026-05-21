package dev.juanchi.lab.glassfish;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;

import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.format.DateTimeParseException;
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
    if (request == null || !hasText(request.type())) {
      return ShipmentEventResult.badRequest("type is required");
    }
    if (!hasText(request.locationCode())) {
      return ShipmentEventResult.badRequest("locationCode is required");
    }
    if (!hasText(request.occurredAt())) {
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

    try (var connection = requireDataSourceProvider().getConnection()) {
      var previousAutoCommit = connection.getAutoCommit();
      connection.setAutoCommit(false);
      try {
        var shipment = findShipment(connection, trackingId);
        if (shipment == null) {
          connection.rollback();
          return ShipmentEventResult.notFound();
        }

        var locationId = findLocationId(connection, request.locationCode());
        if (locationId == null) {
          connection.rollback();
          return ShipmentEventResult.badRequest("locationCode does not exist");
        }

        var delayMinutes = delayMinutes(type, shipment.promisedDeliveryAt(), occurredAt);
        var status = nextStatus(type);
        var etaAt = occurredAt.plus(Duration.ofMinutes(delayMinutes));
        var delayed = delayMinutes > 0;

        insertEvent(connection, shipment.id(), type, locationId, occurredAt);

        var shipmentUpdateCount = updateShipment(connection, shipment.id(), status);
        var snapshotUpdateCount = updateSnapshot(connection, shipment.id(), type, locationId, etaAt, delayMinutes, delayed);

        if (shipmentUpdateCount != 1) {
          throw new IllegalStateException("expected to update one shipment row");
        }
        if (snapshotUpdateCount != 1) {
          throw new IllegalStateException("expected to update one shipment snapshot row");
        }

        connection.commit();
        return ShipmentEventResult.accepted();
      } catch (SQLException | RuntimeException exception) {
        rollback(connection, exception);
        throw exception;
      } finally {
        connection.setAutoCommit(previousAutoCommit);
      }
    } catch (SQLException exception) {
      throw new IllegalStateException("Failed to record shipment event in PostgreSQL", exception);
    }
  }

  private ShipmentRow findShipment(Connection connection, String trackingId) throws SQLException {
    try (var statement = prepareFindShipmentStatement(connection, trackingId);
         var resultSet = statement.executeQuery()) {
      if (!resultSet.next()) {
        return null;
      }

      return new ShipmentRow(
        (UUID) resultSet.getObject("id"),
        resultSet.getTimestamp("promised_delivery_at").toInstant()
      );
    }
  }

  private PreparedStatement prepareFindShipmentStatement(Connection connection, String trackingId) throws SQLException {
    var statement = connection.prepareStatement("""
      SELECT id, promised_delivery_at
      FROM shipment
      WHERE tracking_id = ?
      """);
    statement.setString(1, trackingId);
    return statement;
  }

  private UUID findLocationId(Connection connection, String locationCode) throws SQLException {
    try (var statement = prepareFindLocationStatement(connection, locationCode);
         var resultSet = statement.executeQuery()) {
      if (!resultSet.next()) {
        return null;
      }

      return (UUID) resultSet.getObject("id");
    }
  }

  private PreparedStatement prepareFindLocationStatement(Connection connection, String locationCode) throws SQLException {
    var statement = connection.prepareStatement("""
      SELECT id
      FROM location
      WHERE code = ?
      """);
    statement.setString(1, locationCode);
    return statement;
  }

  private void insertEvent(
    Connection connection,
    UUID shipmentId,
    ShipmentEventType type,
    UUID locationId,
    Instant occurredAt
  ) throws SQLException {
    try (var statement = prepareInsertEventStatement(connection, shipmentId, type, locationId, occurredAt)) {
      statement.executeUpdate();
    }
  }

  private PreparedStatement prepareInsertEventStatement(
    Connection connection,
    UUID shipmentId,
    ShipmentEventType type,
    UUID locationId,
    Instant occurredAt
  ) throws SQLException {
    var statement = connection.prepareStatement("""
      INSERT INTO shipment_event (shipment_id, type, location_id, occurred_at)
      VALUES (?, ?, ?, ?)
      """);
    statement.setObject(1, shipmentId);
    statement.setString(2, type.name());
    statement.setObject(3, locationId);
    statement.setTimestamp(4, Timestamp.from(occurredAt));
    return statement;
  }

  private int updateShipment(Connection connection, UUID shipmentId, String status) throws SQLException {
    try (var statement = prepareUpdateShipmentStatement(connection, shipmentId, status)) {
      return statement.executeUpdate();
    }
  }

  private PreparedStatement prepareUpdateShipmentStatement(
    Connection connection,
    UUID shipmentId,
    String status
  ) throws SQLException {
    var statement = connection.prepareStatement("""
      UPDATE shipment
      SET status = ?
      WHERE id = ?
      """);
    statement.setString(1, status);
    statement.setObject(2, shipmentId);
    return statement;
  }

  private int updateSnapshot(
    Connection connection,
    UUID shipmentId,
    ShipmentEventType type,
    UUID locationId,
    Instant etaAt,
    int delayMinutes,
    boolean delayed
  ) throws SQLException {
    try (var statement = prepareUpdateSnapshotStatement(connection, shipmentId, type, locationId, etaAt, delayMinutes, delayed)) {
      return statement.executeUpdate();
    }
  }

  private PreparedStatement prepareUpdateSnapshotStatement(
    Connection connection,
    UUID shipmentId,
    ShipmentEventType type,
    UUID locationId,
    Instant etaAt,
    int delayMinutes,
    boolean delayed
  ) throws SQLException {
    var statement = connection.prepareStatement("""
      UPDATE shipment_snapshot
      SET last_event_type = ?,
          last_location_id = ?,
          eta_at = ?,
          delay_minutes = ?,
          is_delayed = ?,
          updated_at = now()
      WHERE shipment_id = ?
      """);
    statement.setString(1, type.name());
    statement.setObject(2, locationId);
    statement.setTimestamp(3, Timestamp.from(etaAt));
    statement.setInt(4, delayMinutes);
    statement.setBoolean(5, delayed);
    statement.setObject(6, shipmentId);
    return statement;
  }

  private void rollback(Connection connection, Exception cause) {
    try {
      connection.rollback();
    } catch (SQLException rollbackException) {
      cause.addSuppressed(rollbackException);
    }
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

  private boolean hasText(String value) {
    return value != null && !value.isBlank();
  }

  private PostgresDataSourceProvider requireDataSourceProvider() {
    if (dataSourceProvider == null) {
      throw new IllegalStateException("PostgresDataSourceProvider is not configured");
    }
    return dataSourceProvider;
  }

  private record ShipmentRow(UUID id, Instant promisedDeliveryAt) {
  }
}
