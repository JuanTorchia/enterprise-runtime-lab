package dev.juanchi.lab.payara;

import jakarta.enterprise.context.ApplicationScoped;

import java.time.Instant;
import java.util.Optional;

@ApplicationScoped
public class InMemoryShipmentRepository implements ShipmentRepository {
  private static final ShipmentDto DELAYED_SHIPMENT = new ShipmentDto(
    "TRK-00000002",
    "Nativo Digital",
    "DELAYED",
    "ARRIVAL_DELAYED",
    "COR",
    Instant.parse("2026-05-23T14:30:00Z"),
    45,
    true
  );

  @Override
  public Optional<ShipmentDto> findByTrackingId(String trackingId) {
    if (DELAYED_SHIPMENT.trackingId().equals(trackingId)) {
      return Optional.of(DELAYED_SHIPMENT);
    }

    return Optional.empty();
  }
}
