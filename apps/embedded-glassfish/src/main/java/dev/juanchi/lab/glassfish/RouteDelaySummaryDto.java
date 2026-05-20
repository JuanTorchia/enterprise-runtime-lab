package dev.juanchi.lab.glassfish;

public record RouteDelaySummaryDto(
  String routeCode,
  int delayedShipments,
  int totalDelayMinutes
) {
}
