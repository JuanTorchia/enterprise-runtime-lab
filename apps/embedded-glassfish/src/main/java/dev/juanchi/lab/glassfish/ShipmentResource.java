package dev.juanchi.lab.glassfish;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.EntityTag;
import jakarta.ws.rs.core.GenericType;
import jakarta.ws.rs.core.Link;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.MultivaluedHashMap;
import jakarta.ws.rs.core.MultivaluedMap;
import jakarta.ws.rs.core.NewCookie;
import jakarta.ws.rs.core.Response;

import java.lang.annotation.Annotation;
import java.net.URI;
import java.util.Date;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

@ApplicationScoped
@Path("/")
@Produces(MediaType.APPLICATION_JSON)
public class ShipmentResource {
  private final ShipmentRepository repository;

  public ShipmentResource() {
    this(trackingId -> java.util.Optional.empty());
  }

  @Inject
  public ShipmentResource(ShipmentRepository repository) {
    this.repository = repository;
  }

  @GET
  @Path("health")
  public StatusDto health() {
    return new StatusDto("UP");
  }

  @GET
  @Path("ready")
  public StatusDto ready() {
    return new StatusDto("UP");
  }

  @GET
  @Path("shipments/{trackingId}")
  public Response findShipment(@PathParam("trackingId") String trackingId) {
    return repository.findByTrackingId(trackingId)
      .map(shipment -> new ResourceResponse(Response.Status.OK, shipment))
      .orElseGet(() -> new ResourceResponse(Response.Status.NOT_FOUND, null));
  }

  public record StatusDto(String status) {
  }

  private static final class ResourceResponse extends Response {
    private final Status status;
    private final Object entity;

    private ResourceResponse(Status status, Object entity) {
      this.status = status;
      this.entity = entity;
    }

    @Override
    public int getStatus() {
      return status.getStatusCode();
    }

    @Override
    public StatusType getStatusInfo() {
      return status;
    }

    @Override
    public Object getEntity() {
      return entity;
    }

    @Override
    public <T> T readEntity(Class<T> entityType) {
      return entityType.cast(entity);
    }

    @Override
    @SuppressWarnings("unchecked")
    public <T> T readEntity(GenericType<T> entityType) {
      return (T) entityType.getRawType().cast(entity);
    }

    @Override
    public <T> T readEntity(Class<T> entityType, Annotation[] annotations) {
      return readEntity(entityType);
    }

    @Override
    public <T> T readEntity(GenericType<T> entityType, Annotation[] annotations) {
      return readEntity(entityType);
    }

    @Override
    public boolean hasEntity() {
      return entity != null;
    }

    @Override
    public boolean bufferEntity() {
      return true;
    }

    @Override
    public void close() {
    }

    @Override
    public MediaType getMediaType() {
      return MediaType.APPLICATION_JSON_TYPE;
    }

    @Override
    public Locale getLanguage() {
      return null;
    }

    @Override
    public int getLength() {
      return -1;
    }

    @Override
    public Set<String> getAllowedMethods() {
      return Set.of();
    }

    @Override
    public Map<String, NewCookie> getCookies() {
      return Map.of();
    }

    @Override
    public EntityTag getEntityTag() {
      return null;
    }

    @Override
    public Date getDate() {
      return null;
    }

    @Override
    public Date getLastModified() {
      return null;
    }

    @Override
    public URI getLocation() {
      return null;
    }

    @Override
    public Set<Link> getLinks() {
      return Set.of();
    }

    @Override
    public boolean hasLink(String relation) {
      return false;
    }

    @Override
    public Link getLink(String relation) {
      return null;
    }

    @Override
    public Link.Builder getLinkBuilder(String relation) {
      return null;
    }

    @Override
    public MultivaluedMap<String, Object> getMetadata() {
      return new MultivaluedHashMap<>();
    }

    @Override
    public MultivaluedMap<String, String> getStringHeaders() {
      return new MultivaluedHashMap<>();
    }

    @Override
    public String getHeaderString(String name) {
      return null;
    }
  }
}
