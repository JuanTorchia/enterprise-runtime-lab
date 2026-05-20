package dev.juanchi.lab.springboot;

public record ShipmentDto(
  String trackingId,
  String customerName,
  String status,
  String lastEventType,
  String lastLocationCode,
  String etaAt,
  int delayMinutes,
  boolean delayed
) {
}
