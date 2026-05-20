package dev.juanchi.lab.glassfish;

import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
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
}
