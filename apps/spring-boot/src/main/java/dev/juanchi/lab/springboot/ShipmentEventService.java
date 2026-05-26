package dev.juanchi.lab.springboot;

import java.time.Instant;
import java.time.format.DateTimeParseException;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;

@Service
public class ShipmentEventService {
  private final ShipmentEventRepository repository;

  public ShipmentEventService(ShipmentEventRepository repository) {
    this.repository = repository;
  }

  public ShipmentEventResult recordEvent(String trackingId, CreateShipmentEventRequest request) {
    if (request == null || !StringUtils.hasText(request.type())) {
      return ShipmentEventResult.badRequest("type is required");
    }
    if (!StringUtils.hasText(request.locationCode())) {
      return ShipmentEventResult.badRequest("locationCode is required");
    }
    if (!StringUtils.hasText(request.occurredAt())) {
      return ShipmentEventResult.badRequest("occurredAt is required");
    }

    ShipmentEventType type;
    try {
      type = ShipmentEventType.valueOf(request.type());
    } catch (IllegalArgumentException exception) {
      return ShipmentEventResult.badRequest("type is invalid");
    }

    Instant occurredAt;
    try {
      occurredAt = Instant.parse(request.occurredAt());
    } catch (DateTimeParseException exception) {
      return ShipmentEventResult.badRequest("occurredAt is invalid");
    }

    return repository.recordEvent(trackingId, type, request.locationCode(), occurredAt);
  }
}
