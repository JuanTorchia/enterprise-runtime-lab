package dev.juanchi.lab.springboot;

import java.util.List;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class ShipmentController {
  private final ShipmentService service;
  private final OperationsRepository operationsRepository;

  public ShipmentController(ShipmentService service, OperationsRepository operationsRepository) {
    this.service = service;
    this.operationsRepository = operationsRepository;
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
  public List<DelayedShipmentDto> delayedShipments() {
    return operationsRepository.findDelayedShipments();
  }

  @GetMapping("/operations/route-delay-summary")
  public List<RouteDelaySummaryDto> routeDelaySummary() {
    return operationsRepository.summarizeRouteDelays();
  }

  @GetMapping("/operations/customer-volume-summary")
  public List<CustomerVolumeSummaryDto> customerVolumeSummary() {
    return operationsRepository.summarizeCustomerVolume();
  }
}
