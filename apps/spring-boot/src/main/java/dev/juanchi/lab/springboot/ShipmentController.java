package dev.juanchi.lab.springboot;

import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class ShipmentController {
  private final ShipmentService service;

  public ShipmentController(ShipmentService service) {
    this.service = service;
  }

  @GetMapping("/health")
  Map<String, String> health() {
    return Map.of("status", "UP");
  }

  @GetMapping("/ready")
  Map<String, String> ready() {
    return Map.of("status", "READY");
  }

  @GetMapping("/shipments/{trackingId}")
  ResponseEntity<ShipmentDto> findByTrackingId(@PathVariable("trackingId") String trackingId) {
    return service.findByTrackingId(trackingId)
      .map(ResponseEntity::ok)
      .orElseGet(() -> ResponseEntity.notFound().build());
  }

  @GetMapping("/operations/delayed-shipments")
  public Object delayedShipments() {
    return Map.of("status", "implemented-in-benchmark-slice");
  }

  @GetMapping("/operations/route-delay-summary")
  public Object routeDelaySummary() {
    return Map.of("status", "implemented-in-benchmark-slice");
  }

  @GetMapping("/operations/customer-volume-summary")
  public Object customerVolumeSummary() {
    return Map.of("status", "implemented-in-benchmark-slice");
  }
}
