package dev.juanchi.lab.payara;

import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class ShipmentResourceTest {
  @Test
  void returnsNotFoundForMissingShipment() {
    var resource = new ShipmentResource(trackingId -> Optional.empty());

    var response = resource.findShipment("TRK-404");

    assertEquals(404, response.getStatus());
  }

  @Test
  void returnsShipmentForKnownTrackingId() {
    var resource = new ShipmentResource(trackingId -> Optional.of(new ShipmentDto(
      "TRK-00000002",
      "Nativo Digital",
      "DELAYED",
      "ARRIVAL_DELAYED",
      "COR",
      Instant.parse("2026-05-23T14:30:00Z"),
      45,
      true
    )));

    var response = resource.findShipment("TRK-00000002");

    assertEquals(200, response.getStatus());
    assertTrue(response.getEntity() instanceof ShipmentDto);
    var shipment = (ShipmentDto) response.getEntity();
    assertEquals("TRK-00000002", shipment.trackingId());
    assertEquals("DELAYED", shipment.status());
  }

  @Test
  void failsClearlyWhenRepositoryIsNotConfigured() {
    var resource = new ShipmentResource();

    var exception = assertThrows(IllegalStateException.class, () -> resource.findShipment("TRK-00000002"));

    assertEquals("ShipmentRepository is not configured", exception.getMessage());
  }

  @Test
  void inMemoryRepositoryReturnsDelayedSeedShipmentOnly() {
    var repository = new InMemoryShipmentRepository();

    var shipment = repository.findByTrackingId("TRK-00000002");
    var missingShipment = repository.findByTrackingId("TRK-404");

    assertTrue(shipment.isPresent());
    assertEquals("TRK-00000002", shipment.orElseThrow().trackingId());
    assertEquals("DELAYED", shipment.orElseThrow().status());
    assertTrue(missingShipment.isEmpty());
  }
}
