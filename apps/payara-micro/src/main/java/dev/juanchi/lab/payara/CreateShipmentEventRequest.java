package dev.juanchi.lab.payara;

public record CreateShipmentEventRequest(String type, String locationCode, String occurredAt) {
}
