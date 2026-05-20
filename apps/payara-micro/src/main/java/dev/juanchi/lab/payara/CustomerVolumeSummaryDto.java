package dev.juanchi.lab.payara;

public record CustomerVolumeSummaryDto(
  String customerName,
  int shipmentCount
) {
}
