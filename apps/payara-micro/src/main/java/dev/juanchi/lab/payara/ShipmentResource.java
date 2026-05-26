package dev.juanchi.lab.payara;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.QueryParam;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;

import java.util.Map;

@ApplicationScoped
@Path("/")
@Produces(MediaType.APPLICATION_JSON)
public class ShipmentResource {
  private final ShipmentRepository repository;
  private final OperationsRepository operationsRepository;
  private final ShipmentEventService shipmentEventService;

  public ShipmentResource() {
    this.repository = null;
    this.operationsRepository = null;
    this.shipmentEventService = null;
  }

  @Inject
  public ShipmentResource(
    ShipmentRepository repository,
    OperationsRepository operationsRepository,
    ShipmentEventService shipmentEventService
  ) {
    this.repository = repository;
    this.operationsRepository = operationsRepository;
    this.shipmentEventService = shipmentEventService;
  }

  ShipmentResource(ShipmentRepository repository, OperationsRepository operationsRepository) {
    this(repository, operationsRepository, null);
  }

  ShipmentResource(ShipmentRepository repository) {
    this(repository, null);
  }

  @GET
  @Path("health")
  public Response health() {
    return Response.ok(new StatusDto("UP")).build();
  }

  @GET
  @Path("ready")
  public Response ready() {
    return Response.ok(new StatusDto("UP")).build();
  }

  @GET
  @Path("shipments/{trackingId}")
  public Response findShipment(@PathParam("trackingId") String trackingId) {
    if (repository == null) {
      throw new IllegalStateException("ShipmentRepository is not configured");
    }

    return repository.findByTrackingId(trackingId)
      .map(shipment -> Response.ok(shipment).build())
      .orElseGet(() -> Response.status(Response.Status.NOT_FOUND).build());
  }

  @POST
  @Path("shipments/{trackingId}/events")
  public Response recordEvent(@PathParam("trackingId") String trackingId, CreateShipmentEventRequest request) {
    var result = requireShipmentEventService().recordEvent(trackingId, request);
    return switch (result.status()) {
      case ACCEPTED -> Response.accepted().build();
      case NOT_FOUND -> Response.status(Response.Status.NOT_FOUND).build();
      case BAD_REQUEST -> Response.status(Response.Status.BAD_REQUEST).entity(Map.of("error", result.error())).build();
    };
  }

  @GET
  @Path("operations/delayed-shipments")
  public Response delayedShipments(@QueryParam("limit") Integer limit, @QueryParam("offset") Integer offset) {
    try {
      return Response.ok(requireOperationsRepository().findDelayedShipments(QueryWindow.of(limit, offset))).build();
    } catch (IllegalArgumentException exception) {
      return Response.status(Response.Status.BAD_REQUEST).entity(Map.of("error", exception.getMessage())).build();
    }
  }

  @GET
  @Path("operations/route-delay-summary")
  public Response routeDelaySummary() {
    return Response.ok(requireOperationsRepository().summarizeRouteDelays()).build();
  }

  @GET
  @Path("operations/customer-volume-summary")
  public Response customerVolumeSummary() {
    return Response.ok(requireOperationsRepository().summarizeCustomerVolume()).build();
  }

  private OperationsRepository requireOperationsRepository() {
    if (operationsRepository == null) {
      throw new IllegalStateException("OperationsRepository is not configured");
    }

    return operationsRepository;
  }

  private ShipmentEventService requireShipmentEventService() {
    if (shipmentEventService == null) {
      throw new IllegalStateException("ShipmentEventService is not configured");
    }

    return shipmentEventService;
  }

  public record StatusDto(String status) {
  }
}
