package dev.juanchi.lab.glassfish;

import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ShipmentResourceTest {
  @Test
  void returnsShipmentFromRepository() {
    var resource = new ShipmentResource(trackingId -> Optional.of(new ShipmentDto(
      trackingId,
      "Acme Manufacturing",
      "IN_TRANSIT",
      "DEPARTED",
      "BUE",
      Instant.parse("2026-05-22T11:00:00Z"),
      0,
      false
    )));

    var response = resource.findShipment("TRK-00000001");

    assertEquals(200, response.getStatus());
    assertTrue(response.getEntity() instanceof ShipmentDto);
  }

  @Test
  void returnsNotFoundWhenRepositoryHasNoShipment() {
    var resource = new ShipmentResource(trackingId -> Optional.empty());

    var response = resource.findShipment("TRK-404");

    assertEquals(404, response.getStatus());
  }

  @Test
  void failsClearlyWhenRepositoryIsNotConfigured() {
    var resource = new ShipmentResource();

    var exception = assertThrows(IllegalStateException.class, () -> resource.findShipment("TRK-00000001"));

    assertEquals("ShipmentRepository is not configured", exception.getMessage());
  }

  @Test
  void inMemoryRepositoryReturnsSeedShipmentOnly() {
    var repository = new InMemoryShipmentRepository();

    var shipment = repository.findByTrackingId("TRK-00000001");
    var missingShipment = repository.findByTrackingId("TRK-404");

    assertTrue(shipment.isPresent());
    assertEquals("TRK-00000001", shipment.orElseThrow().trackingId());
    assertTrue(missingShipment.isEmpty());
  }
}
