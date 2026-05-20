package dev.juanchi.lab.payara;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;

@ApplicationScoped
@Path("/")
@Produces(MediaType.APPLICATION_JSON)
public class ShipmentResource {
  private final ShipmentRepository repository;

  public ShipmentResource() {
    this.repository = null;
  }

  @Inject
  public ShipmentResource(ShipmentRepository repository) {
    this.repository = repository;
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

  public record StatusDto(String status) {
  }
}
