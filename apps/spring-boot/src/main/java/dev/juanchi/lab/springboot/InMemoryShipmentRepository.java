package dev.juanchi.lab.springboot;

import java.util.Optional;
import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Repository;

@Repository
@Profile("test")
public class InMemoryShipmentRepository implements ShipmentRepository {
  private static final ShipmentDto SHIPMENT = new ShipmentDto(
    "TRK-00000001",
    "Nativo Digital",
    "IN_TRANSIT",
    "DEPARTED",
    "BUE",
    "2026-05-21T15:30:00Z",
    0,
    false
  );

  @Override
  public Optional<ShipmentDto> findByTrackingId(String trackingId) {
    if (SHIPMENT.trackingId().equals(trackingId)) {
      return Optional.of(SHIPMENT);
    }

    return Optional.empty();
  }
}
