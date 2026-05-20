package dev.juanchi.lab.glassfish;

import jakarta.enterprise.context.ApplicationScoped;

import java.time.Instant;
import java.util.Optional;

@ApplicationScoped
public class InMemoryShipmentRepository implements ShipmentRepository {
  private static final ShipmentDto TEST_SHIPMENT = new ShipmentDto(
    "TRK-00000001",
    "Acme Manufacturing",
    "IN_TRANSIT",
    "DEPARTED",
    "BUE",
    Instant.parse("2026-05-22T11:00:00Z"),
    0,
    false
  );

  @Override
  public Optional<ShipmentDto> findByTrackingId(String trackingId) {
    if (TEST_SHIPMENT.trackingId().equals(trackingId)) {
      return Optional.of(TEST_SHIPMENT);
    }

    return Optional.empty();
  }
}
