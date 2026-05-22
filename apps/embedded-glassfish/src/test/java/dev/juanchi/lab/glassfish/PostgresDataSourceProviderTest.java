package dev.juanchi.lab.glassfish;

import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;

class PostgresDataSourceProviderTest {
  @Test
  void readsPoolConfigurationFromSystemProperties() {
    System.setProperty("shipment.db.url", "jdbc:postgresql://db.example/shipments");
    System.setProperty("shipment.db.user", "lab");
    System.setProperty("shipment.db.password", "secret");
    System.setProperty("shipment.db.pool.max", "7");
    System.setProperty("shipment.db.pool.minIdle", "3");
    System.setProperty("shipment.db.pool.connectionTimeoutMs", "12345");
    System.setProperty("shipment.db.pool.idleTimeoutMs", "23456");
    System.setProperty("shipment.db.pool.maxLifetimeMs", "34567");

    try {
      var config = PostgresDataSourceProvider.createConfig();

      assertEquals("jdbc:postgresql://db.example/shipments", config.getJdbcUrl());
      assertEquals("org.postgresql.Driver", config.getDriverClassName());
      assertEquals("lab", config.getUsername());
      assertEquals("secret", config.getPassword());
      assertEquals(7, config.getMaximumPoolSize());
      assertEquals(3, config.getMinimumIdle());
      assertEquals(12345, config.getConnectionTimeout());
      assertEquals(23456, config.getIdleTimeout());
      assertEquals(34567, config.getMaxLifetime());
    } finally {
      System.clearProperty("shipment.db.url");
      System.clearProperty("shipment.db.user");
      System.clearProperty("shipment.db.password");
      System.clearProperty("shipment.db.pool.max");
      System.clearProperty("shipment.db.pool.minIdle");
      System.clearProperty("shipment.db.pool.connectionTimeoutMs");
      System.clearProperty("shipment.db.pool.idleTimeoutMs");
      System.clearProperty("shipment.db.pool.maxLifetimeMs");
    }
  }
}
