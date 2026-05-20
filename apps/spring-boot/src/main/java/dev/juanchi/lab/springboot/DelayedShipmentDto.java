package dev.juanchi.lab.springboot;

public record DelayedShipmentDto(
  String trackingId,
  String status,
  int delayMinutes,
  String etaAt
) {
}
