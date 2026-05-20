package dev.juanchi.lab.glassfish;

public record DelayedShipmentDto(
  String trackingId,
  String status,
  int delayMinutes,
  String etaAt
) {
}
