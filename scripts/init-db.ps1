param(
  [string]$Dataset = "small"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$migration = Join-Path $root "shared\db\migrations\V1__initial_schema.sql"
$seed = Join-Path $root "shared\db\seed\$Dataset.sql"

if (!(Test-Path $seed)) {
  throw "Seed file not found: $seed"
}

docker compose up -d postgres
docker exec enterprise-runtime-lab-postgres sh -c "until pg_isready -U shipments -d shipments; do sleep 1; done"
Get-Content $migration | docker exec -i enterprise-runtime-lab-postgres psql -U shipments -d shipments
Get-Content $seed | docker exec -i enterprise-runtime-lab-postgres psql -U shipments -d shipments
docker exec enterprise-runtime-lab-postgres psql -U shipments -d shipments -c "SELECT COUNT(*) AS shipments FROM shipment;"
