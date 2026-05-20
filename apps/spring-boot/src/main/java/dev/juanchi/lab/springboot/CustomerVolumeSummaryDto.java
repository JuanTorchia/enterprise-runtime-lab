package dev.juanchi.lab.springboot;

public record CustomerVolumeSummaryDto(
  String customerName,
  int shipmentCount
) {
}
