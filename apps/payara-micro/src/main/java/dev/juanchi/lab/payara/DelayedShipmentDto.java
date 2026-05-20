package dev.juanchi.lab.payara;

public record DelayedShipmentDto(
  String trackingId,
  String status,
  int delayMinutes,
  String etaAt
) {
}
