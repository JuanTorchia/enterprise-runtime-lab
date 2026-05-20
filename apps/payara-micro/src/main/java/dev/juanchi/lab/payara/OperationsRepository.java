package dev.juanchi.lab.payara;

import java.util.List;

public interface OperationsRepository {
  List<DelayedShipmentDto> findDelayedShipments();

  List<RouteDelaySummaryDto> summarizeRouteDelays();

  List<CustomerVolumeSummaryDto> summarizeCustomerVolume();
}
