$ErrorActionPreference = "Stop"
$GlassFishEmbeddedVersion = "8.0.2"
$PayaraMicroVersion = "7.2026.4"

mvn -q package -DskipTests
if ($LASTEXITCODE -ne 0) {
  exit $LASTEXITCODE
}

mvn -q dependency:copy "-Dartifact=org.glassfish.main.extras:glassfish-embedded-all:$GlassFishEmbeddedVersion`:jar" "-DoutputDirectory=target/glassfish"
if ($LASTEXITCODE -ne 0) {
  exit $LASTEXITCODE
}

mvn -q dependency:copy "-Dartifact=fish.payara.extras:payara-micro:$PayaraMicroVersion`:jar" "-DoutputDirectory=target/payara"
exit $LASTEXITCODE
