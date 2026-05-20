package dev.juanchi.lab.springboot;

import java.util.Optional;
import org.springframework.stereotype.Service;

@Service
public class ShipmentService {
  private final ShipmentRepository repository;

  public ShipmentService(ShipmentRepository repository) {
    this.repository = repository;
  }

  public Optional<ShipmentDto> findByTrackingId(String trackingId) {
    return repository.findByTrackingId(trackingId);
  }
}
