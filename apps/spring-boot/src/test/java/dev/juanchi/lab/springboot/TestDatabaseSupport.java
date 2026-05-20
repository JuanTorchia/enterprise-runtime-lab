package dev.juanchi.lab.springboot;

import org.springframework.core.io.FileSystemResource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.init.ResourceDatabasePopulator;

import javax.sql.DataSource;
import java.nio.file.Files;
import java.nio.file.Path;

final class TestDatabaseSupport {
  private static final String RESET_SQL = """
    DROP TABLE IF EXISTS shipment_snapshot, shipment_event, shipment, route_leg, route, location, customer CASCADE;
    """;

  private TestDatabaseSupport() {
  }

  static void resetAndSeed(JdbcTemplate jdbcTemplate, DataSource dataSource) {
    jdbcTemplate.execute(RESET_SQL);

    var root = findRepoRoot();
    var migration = root.resolve("shared/db/migrations/V1__initial_schema.sql");
    var seed = root.resolve("shared/db/seed/small.sql");

    var populator = new ResourceDatabasePopulator(
      new FileSystemResource(migration),
      new FileSystemResource(seed)
    );
    populator.execute(dataSource);
  }

  private static Path findRepoRoot() {
    var current = Path.of("").toAbsolutePath();
    while (current != null) {
      if (Files.exists(current.resolve("shared/db/migrations/V1__initial_schema.sql"))) {
        return current;
      }
      current = current.getParent();
    }

    throw new IllegalStateException("Could not locate enterprise-runtime-lab repo root from test working directory");
  }
}
