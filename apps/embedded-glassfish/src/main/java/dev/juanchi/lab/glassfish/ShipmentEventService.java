package dev.juanchi.lab.glassfish;

public interface ShipmentEventService {
  ShipmentEventResult recordEvent(String trackingId, CreateShipmentEventRequest request);
}
