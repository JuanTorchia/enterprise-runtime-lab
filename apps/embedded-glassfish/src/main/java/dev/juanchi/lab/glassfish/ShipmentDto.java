package dev.juanchi.lab.glassfish;

import java.time.Instant;

public record ShipmentDto(
  String trackingId,
  String customerName,
  String status,
  String lastEventType,
  String lastLocationCode,
  Instant etaAt,
  int delayMinutes,
  boolean delayed
) {
}
