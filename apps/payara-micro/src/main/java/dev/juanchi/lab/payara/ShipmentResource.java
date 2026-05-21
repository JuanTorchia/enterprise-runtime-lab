package dev.juanchi.lab.payara;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.ws.rs.GET;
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

  public ShipmentResource() {
    this.repository = null;
    this.operationsRepository = null;
  }

  @Inject
  public ShipmentResource(ShipmentRepository repository, OperationsRepository operationsRepository) {
    this.repository = repository;
    this.operationsRepository = operationsRepository;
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

  public record StatusDto(String status) {
  }
}
