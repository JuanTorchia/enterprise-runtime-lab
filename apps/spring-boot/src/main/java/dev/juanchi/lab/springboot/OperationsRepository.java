package dev.juanchi.lab.springboot;

import java.util.List;

public interface OperationsRepository {
  List<DelayedShipmentDto> findDelayedShipments();

  List<RouteDelaySummaryDto> summarizeRouteDelays();

  List<CustomerVolumeSummaryDto> summarizeCustomerVolume();
}
