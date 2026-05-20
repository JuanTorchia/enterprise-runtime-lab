param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro")]
  [string]$Runtime = "spring-boot",
  [int]$Port = 8080
)

$ErrorActionPreference = "Stop"
$GlassFishEmbeddedVersion = "8.0.2"

switch ($Runtime) {
  "spring-boot" {
    mvn -pl apps/spring-boot spring-boot:run "-Dspring-boot.run.arguments=--server.port=$Port"
    exit $LASTEXITCODE
  }
  "embedded-glassfish" {
    mvn -q -pl apps/embedded-glassfish package -DskipTests
    if ($LASTEXITCODE -ne 0) {
      exit $LASTEXITCODE
    }

    $artifact = "org.glassfish.main.extras:glassfish-embedded-all:$GlassFishEmbeddedVersion`:jar"
    mvn -q dependency:copy "-Dartifact=$artifact" "-DoutputDirectory=target/glassfish"
    if ($LASTEXITCODE -ne 0) {
      exit $LASTEXITCODE
    }

    $jar = Join-Path (Get-Location) "target\glassfish\glassfish-embedded-all-$GlassFishEmbeddedVersion.jar"
    $war = Join-Path (Get-Location) "apps\embedded-glassfish\target\embedded-glassfish-0.1.0-SNAPSHOT.war"

    java "-Dshipment.db.url=jdbc:postgresql://localhost:55432/shipments" `
      "-Dshipment.db.user=shipments" `
      "-Dshipment.db.password=shipments" `
      -jar $jar "--httpPort=$Port" $war
    exit $LASTEXITCODE
  }
  "payara-micro" {
    Write-Host "Build the WAR with: mvn -pl apps/payara-micro package"
    Write-Host "Run command must be finalized after selecting the Payara Micro artifact version."
    exit 1
  }
}
