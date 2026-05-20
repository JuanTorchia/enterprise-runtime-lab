package dev.juanchi.lab.springboot;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest
@ActiveProfiles("default")
class JdbcShipmentRepositoryTest {
  private final ShipmentRepository repository;

  @Autowired
  JdbcShipmentRepositoryTest(ShipmentRepository repository) {
    this.repository = repository;
  }

  @Test
  void readsSeededShipmentFromPostgres() {
    var shipment = repository.findByTrackingId("TRK-00000002");

    assertThat(shipment).isPresent();
    assertThat(shipment.get().status()).isEqualTo("DELAYED");
    assertThat(shipment.get().delayed()).isTrue();
  }
}
