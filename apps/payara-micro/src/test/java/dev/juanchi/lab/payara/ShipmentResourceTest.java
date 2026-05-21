package dev.juanchi.lab.payara;

import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;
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
  void returnsDelayedShipmentsFromOperationsRepository() {
    var resource = new ShipmentResource(
      trackingId -> Optional.empty(),
      new StaticOperationsRepository()
    );

    var response = resource.delayedShipments(25, 5);

    assertEquals(200, response.getStatus());
    assertTrue(response.getEntity() instanceof List<?>);
  }

  @Test
  void rejectsInvalidDelayedShipmentLimit() {
    var resource = new ShipmentResource(
      trackingId -> Optional.empty(),
      new StaticOperationsRepository()
    );

    var response = resource.delayedShipments(0, 0);

    assertEquals(400, response.getStatus());
  }

  @Test
  void acceptsShipmentEventFromEventService() {
    var resource = new ShipmentResource(
      trackingId -> Optional.empty(),
      new StaticOperationsRepository(),
      (trackingId, request) -> ShipmentEventResult.accepted()
    );

    var response = resource.recordEvent("TRK-00000001", new CreateShipmentEventRequest(
      "DELAYED",
      "BUE",
      "2026-05-23T12:30:00Z"
    ));

    assertEquals(202, response.getStatus());
  }

  @Test
  void mapsInvalidShipmentEventToBadRequest() {
    var resource = new ShipmentResource(
      trackingId -> Optional.empty(),
      new StaticOperationsRepository(),
      (trackingId, request) -> ShipmentEventResult.badRequest("type is invalid")
    );

    var response = resource.recordEvent("TRK-00000001", new CreateShipmentEventRequest(
      "UNKNOWN",
      "BUE",
      "2026-05-23T12:30:00Z"
    ));

    assertEquals(400, response.getStatus());
  }

  @Test
  void mapsMissingShipmentEventToNotFound() {
    var resource = new ShipmentResource(
      trackingId -> Optional.empty(),
      new StaticOperationsRepository(),
      (trackingId, request) -> ShipmentEventResult.notFound()
    );

    var response = resource.recordEvent("TRK-404", new CreateShipmentEventRequest(
      "DELAYED",
      "BUE",
      "2026-05-23T12:30:00Z"
    ));

    assertEquals(404, response.getStatus());
  }

  @Test
  void returnsRouteDelaySummaryFromOperationsRepository() {
    var resource = new ShipmentResource(
      trackingId -> Optional.empty(),
      new StaticOperationsRepository()
    );

    var response = resource.routeDelaySummary();

    assertEquals(200, response.getStatus());
    assertTrue(response.getEntity() instanceof List<?>);
  }

  @Test
  void returnsCustomerVolumeSummaryFromOperationsRepository() {
    var resource = new ShipmentResource(
      trackingId -> Optional.empty(),
      new StaticOperationsRepository()
    );

    var response = resource.customerVolumeSummary();

    assertEquals(200, response.getStatus());
    assertTrue(response.getEntity() instanceof List<?>);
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

  private static class StaticOperationsRepository implements OperationsRepository {
    @Override
    public List<DelayedShipmentDto> findDelayedShipments(QueryWindow window) {
      assertEquals(25, window.limit());
      assertEquals(5, window.offset());
      return List.of(new DelayedShipmentDto("TRK-00000002", "DELAYED", 360, "2026-05-20T18:00:00Z"));
    }

    @Override
    public List<RouteDelaySummaryDto> summarizeRouteDelays() {
      return List.of(new RouteDelaySummaryDto("BUE-MVD", 1, 360));
    }

    @Override
    public List<CustomerVolumeSummaryDto> summarizeCustomerVolume() {
      return List.of(new CustomerVolumeSummaryDto("Rio Plata Retail", 1));
    }
  }
}
