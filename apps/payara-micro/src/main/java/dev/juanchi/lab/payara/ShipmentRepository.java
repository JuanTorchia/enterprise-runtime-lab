package dev.juanchi.lab.payara;

import java.util.Optional;

@FunctionalInterface
public interface ShipmentRepository {
  Optional<ShipmentDto> findByTrackingId(String trackingId);
}
