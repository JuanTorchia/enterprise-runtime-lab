param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro")]
  [string]$Runtime = "spring-boot",
  [int]$Port = 8080,
  [string[]]$JvmArgs = @(),
  [string]$JvmArgsBase64 = "",
  [int]$DbPoolMax = 20,
  [int]$DbPoolMinIdle = 5,
  [int]$DbConnectionTimeoutMs = 30000,
  [int]$DbIdleTimeoutMs = 600000,
  [int]$DbMaxLifetimeMs = 1800000
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$GlassFishEmbeddedVersion = "8.0.2"
$PayaraMicroVersion = "7.2026.4"

if (![string]::IsNullOrWhiteSpace($JvmArgsBase64)) {
  $jvmArgsJson = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($JvmArgsBase64))
  $decodedJvmArgsJson = ConvertFrom-Json -InputObject $jvmArgsJson
  $decodedJvmArgs = @($decodedJvmArgsJson | ForEach-Object { [string]$_ })
  $JvmArgs = @($JvmArgs) + $decodedJvmArgs
}

$jakartaDbProperties = @(
  "-Dshipment.db.url=jdbc:postgresql://localhost:55432/shipments",
  "-Dshipment.db.user=shipments",
  "-Dshipment.db.password=shipments",
  "-Dshipment.db.pool.max=$DbPoolMax",
  "-Dshipment.db.pool.minIdle=$DbPoolMinIdle",
  "-Dshipment.db.pool.connectionTimeoutMs=$DbConnectionTimeoutMs",
  "-Dshipment.db.pool.idleTimeoutMs=$DbIdleTimeoutMs",
  "-Dshipment.db.pool.maxLifetimeMs=$DbMaxLifetimeMs"
)

switch ($Runtime) {
  "spring-boot" {
    $jar = Join-Path $root "apps\spring-boot\target\spring-boot-0.1.0-SNAPSHOT.jar"
    java @JvmArgs -jar $jar "--server.port=$Port"
    exit $LASTEXITCODE
  }
  "embedded-glassfish" {
    $jar = Join-Path $root "target\glassfish\glassfish-embedded-all-$GlassFishEmbeddedVersion.jar"
    $war = Join-Path $root "apps\embedded-glassfish\target\embedded-glassfish-0.1.0-SNAPSHOT.war"
    java @JvmArgs @jakartaDbProperties -jar $jar "--httpPort=$Port" $war
    exit $LASTEXITCODE
  }
  "payara-micro" {
    $jar = Join-Path $root "target\payara\payara-micro-$PayaraMicroVersion.jar"
    $war = Join-Path $root "apps\payara-micro\target\payara-micro-0.1.0-SNAPSHOT.war"
    java @JvmArgs @jakartaDbProperties -jar $jar "--port" $Port "--noCluster" "--contextroot" "/" "--deploy" $war
    exit $LASTEXITCODE
  }
}
