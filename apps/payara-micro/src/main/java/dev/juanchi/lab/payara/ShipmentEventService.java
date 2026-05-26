package dev.juanchi.lab.payara;

public interface ShipmentEventService {
  ShipmentEventResult recordEvent(String trackingId, CreateShipmentEventRequest request);
}
