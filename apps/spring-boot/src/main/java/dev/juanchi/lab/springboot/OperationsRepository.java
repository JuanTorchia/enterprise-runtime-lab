package dev.juanchi.lab.springboot;

import java.util.List;

public interface OperationsRepository {
  List<DelayedShipmentDto> findDelayedShipments(QueryWindow window);

  List<RouteDelaySummaryDto> summarizeRouteDelays();

  List<CustomerVolumeSummaryDto> summarizeCustomerVolume();
}
