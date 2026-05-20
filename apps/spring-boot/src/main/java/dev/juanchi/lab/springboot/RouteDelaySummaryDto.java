package dev.juanchi.lab.springboot;

public record RouteDelaySummaryDto(
  String routeCode,
  int delayedShipments,
  int totalDelayMinutes
) {
}
