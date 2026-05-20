param(
  [ValidateSet("spring-boot", "embedded-glassfish", "payara-micro")]
  [string]$Runtime = "spring-boot"
)

$ErrorActionPreference = "Stop"

switch ($Runtime) {
  "spring-boot" {
    mvn -pl apps/spring-boot spring-boot:run
    exit $LASTEXITCODE
  }
  "embedded-glassfish" {
    Write-Host "Build the WAR with: mvn -pl apps/embedded-glassfish package"
    Write-Host "Run command must be finalized after selecting the Embedded GlassFish launcher artifact version."
    exit 1
  }
  "payara-micro" {
    Write-Host "Build the WAR with: mvn -pl apps/payara-micro package"
    Write-Host "Run command must be finalized after selecting the Payara Micro artifact version."
    exit 1
  }
}
