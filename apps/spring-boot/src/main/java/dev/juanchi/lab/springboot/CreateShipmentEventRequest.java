package dev.juanchi.lab.springboot;

public record CreateShipmentEventRequest(
  String type,
  String locationCode,
  String occurredAt
) {
}
