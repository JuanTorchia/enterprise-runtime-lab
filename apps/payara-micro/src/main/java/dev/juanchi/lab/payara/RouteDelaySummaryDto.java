package dev.juanchi.lab.payara;

public record RouteDelaySummaryDto(
  String routeCode,
  int delayedShipments,
  int totalDelayMinutes
) {
}
