package dev.juanchi.lab.springboot;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;

import javax.sql.DataSource;

import static org.assertj.core.api.Assertions.assertThat;

@SpringBootTest
class JdbcShipmentRepositoryTest {
  private final ShipmentRepository repository;
  private final JdbcTemplate jdbcTemplate;
  private final DataSource dataSource;

  @Autowired
  JdbcShipmentRepositoryTest(ShipmentRepository repository, JdbcTemplate jdbcTemplate, DataSource dataSource) {
    this.repository = repository;
    this.jdbcTemplate = jdbcTemplate;
    this.dataSource = dataSource;
  }

  @BeforeEach
  void resetDatabase() {
    TestDatabaseSupport.resetAndSeed(jdbcTemplate, dataSource);
  }

  @Test
  void readsSeededShipmentFromPostgres() {
    var shipment = repository.findByTrackingId("TRK-00000002");

    assertThat(shipment).isPresent();
    assertThat(shipment.get().status()).isEqualTo("DELAYED");
    assertThat(shipment.get().delayed()).isTrue();
  }
}
