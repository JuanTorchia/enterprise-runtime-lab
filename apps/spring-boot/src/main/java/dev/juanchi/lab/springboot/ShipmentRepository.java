package dev.juanchi.lab.springboot;

import java.util.Optional;

public interface ShipmentRepository {
  Optional<ShipmentDto> findByTrackingId(String trackingId);
}
