package dev.juanchi.lab.glassfish;

import com.zaxxer.hikari.HikariConfig;
import com.zaxxer.hikari.HikariDataSource;
import jakarta.annotation.PostConstruct;
import jakarta.annotation.PreDestroy;
import jakarta.enterprise.context.ApplicationScoped;

import java.sql.Connection;
import java.sql.SQLException;

@ApplicationScoped
public class PostgresDataSourceProvider {
  private static final String DEFAULT_URL = "jdbc:postgresql://localhost:55432/shipments";
  private static final String DEFAULT_USER = "shipments";
  private static final String DEFAULT_PASSWORD = "shipments";

  private HikariDataSource dataSource;

  @PostConstruct
  void start() {
    dataSource = new HikariDataSource(createConfig());
  }

  @PreDestroy
  void stop() {
    if (dataSource != null) {
      dataSource.close();
    }
  }

  Connection getConnection() throws SQLException {
    if (dataSource == null) {
      start();
    }
    return dataSource.getConnection();
  }

  static HikariConfig createConfig() {
    var config = new HikariConfig();
    config.setDriverClassName("org.postgresql.Driver");
    config.setJdbcUrl(configValue("shipment.db.url", "SHIPMENT_DB_URL", DEFAULT_URL));
    config.setUsername(configValue("shipment.db.user", "SHIPMENT_DB_USER", DEFAULT_USER));
    config.setPassword(configValue("shipment.db.password", "SHIPMENT_DB_PASSWORD", DEFAULT_PASSWORD));
    config.setMaximumPoolSize(integerConfigValue("shipment.db.pool.max", "SHIPMENT_DB_POOL_MAX", 10));
    config.setMinimumIdle(integerConfigValue("shipment.db.pool.minIdle", "SHIPMENT_DB_POOL_MIN_IDLE", 2));
    config.setConnectionTimeout(longConfigValue("shipment.db.pool.connectionTimeoutMs", "SHIPMENT_DB_POOL_CONNECTION_TIMEOUT_MS", 30000));
    config.setIdleTimeout(longConfigValue("shipment.db.pool.idleTimeoutMs", "SHIPMENT_DB_POOL_IDLE_TIMEOUT_MS", 600000));
    config.setMaxLifetime(longConfigValue("shipment.db.pool.maxLifetimeMs", "SHIPMENT_DB_POOL_MAX_LIFETIME_MS", 1800000));
    config.setPoolName("shipment-glassfish-pool");
    return config;
  }

  private static int integerConfigValue(String propertyName, String envName, int defaultValue) {
    var rawValue = configValue(propertyName, envName, Integer.toString(defaultValue));
    try {
      return Integer.parseInt(rawValue);
    } catch (NumberFormatException exception) {
      throw new IllegalArgumentException("Invalid integer configuration for " + propertyName + ": " + rawValue, exception);
    }
  }

  private static long longConfigValue(String propertyName, String envName, long defaultValue) {
    var rawValue = configValue(propertyName, envName, Long.toString(defaultValue));
    try {
      return Long.parseLong(rawValue);
    } catch (NumberFormatException exception) {
      throw new IllegalArgumentException("Invalid long configuration for " + propertyName + ": " + rawValue, exception);
    }
  }

  private static String configValue(String propertyName, String envName, String defaultValue) {
    var propertyValue = System.getProperty(propertyName);
    if (propertyValue != null && !propertyValue.isBlank()) {
      return propertyValue;
    }

    var envValue = System.getenv(envName);
    if (envValue != null && !envValue.isBlank()) {
      return envValue;
    }

    return defaultValue;
  }
}
