param(
  [string]$Dataset = "small"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$migration = Join-Path $root "shared\db\migrations\V1__initial_schema.sql"
$seed = Join-Path $root "shared\db\seed\$Dataset.sql"
$resetSql = "DROP TABLE IF EXISTS shipment_snapshot, shipment_event, shipment, route_leg, route, location, customer CASCADE;"

function Assert-NativeSuccess {
  param(
    [string]$Step
  )

  if ($LASTEXITCODE -ne 0) {
    throw "$Step failed with exit code $LASTEXITCODE"
  }
}

if (!(Test-Path $seed)) {
  throw "Seed file not found: $seed"
}

docker compose -p enterprise-runtime-lab up -d postgres
Assert-NativeSuccess "docker compose up"
docker exec enterprise-runtime-lab-postgres sh -c "until pg_isready -U shipments -d shipments; do sleep 1; done"
Assert-NativeSuccess "postgres readiness check"
$resetSql | docker exec -i enterprise-runtime-lab-postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments
Assert-NativeSuccess "database reset"
Get-Content $migration | docker exec -i enterprise-runtime-lab-postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments
Assert-NativeSuccess "schema migration"
Get-Content $seed | docker exec -i enterprise-runtime-lab-postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments
Assert-NativeSuccess "database seed"
docker exec enterprise-runtime-lab-postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments -c "SELECT COUNT(*) AS shipments FROM shipment;"
Assert-NativeSuccess "shipment count query"
$pgStatStatementsCheck = docker exec enterprise-runtime-lab-postgres psql -v ON_ERROR_STOP=1 -U shipments -d shipments -At -c "SELECT CASE WHEN to_regclass('pg_stat_statements') IS NULL THEN 'missing' ELSE 'available' END;"
Assert-NativeSuccess "pg_stat_statements availability query"
if (($pgStatStatementsCheck -join "").Trim() -ne "available") {
  throw "pg_stat_statements is not available. Recreate the PostgreSQL container so shared_preload_libraries takes effect."
}
