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
  public ShipmentEventResult recordEvent(
    String trackingId,
    ShipmentEventType type,
    String locationCode,
    Instant occurredAt
  ) {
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

    var shipment = shipmentRows.get(0);
    var locationId = locationRows.get(0);
    var delayMinutes = delayMinutes(type, shipment.promisedDeliveryAt(), occurredAt);
    var status = nextStatus(type);
    var etaAt = occurredAt.plus(Duration.ofMinutes(delayMinutes));
    var delayed = delayMinutes > 0;

    jdbcTemplate.update("""
      INSERT INTO shipment_event (shipment_id, type, location_id, occurred_at)
      VALUES (?, ?, ?, ?)
      """, shipment.id(), type.name(), locationId, Timestamp.from(occurredAt));

    var shipmentUpdateCount = jdbcTemplate.update("""
      UPDATE shipment
      SET status = ?
      WHERE id = ?
      """, status, shipment.id());

    var snapshotUpdateCount = jdbcTemplate.update("""
      UPDATE shipment_snapshot
      SET last_event_type = ?,
          last_location_id = ?,
          eta_at = ?,
          delay_minutes = ?,
          is_delayed = ?,
          updated_at = now()
      WHERE shipment_id = ?
      """, type.name(), locationId, Timestamp.from(etaAt), delayMinutes, delayed, shipment.id());

    if (shipmentUpdateCount != 1) {
      throw new IllegalStateException("expected to update one shipment row");
    }
    if (snapshotUpdateCount != 1) {
      throw new IllegalStateException("expected to update one shipment snapshot row");
    }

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
