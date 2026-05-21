package dev.juanchi.lab.springboot;

public record ShipmentEventResult(Status status, String error) {
  public enum Status {
    ACCEPTED,
    NOT_FOUND,
    BAD_REQUEST
  }

  public static ShipmentEventResult accepted() {
    return new ShipmentEventResult(Status.ACCEPTED, null);
  }

  public static ShipmentEventResult notFound() {
    return new ShipmentEventResult(Status.NOT_FOUND, null);
  }

  public static ShipmentEventResult badRequest(String error) {
    return new ShipmentEventResult(Status.BAD_REQUEST, error);
  }
}
