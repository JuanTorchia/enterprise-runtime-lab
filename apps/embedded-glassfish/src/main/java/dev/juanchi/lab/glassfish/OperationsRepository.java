package dev.juanchi.lab.glassfish;

import java.util.List;

public interface OperationsRepository {
  List<DelayedShipmentDto> findDelayedShipments();

  List<RouteDelaySummaryDto> summarizeRouteDelays();

  List<CustomerVolumeSummaryDto> summarizeCustomerVolume();
}
