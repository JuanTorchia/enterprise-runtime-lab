package dev.juanchi.lab.glassfish;

import java.util.Optional;

@FunctionalInterface
public interface ShipmentRepository {
  Optional<ShipmentDto> findByTrackingId(String trackingId);
}
