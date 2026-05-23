#!/usr/bin/env sh
set -eu

SEED_DATASET="${SEED_DATASET:-small}"
MIGRATION="/seed/migrations/V1__initial_schema.sql"
SEED="/seed/seed/${SEED_DATASET}.sql"
RESET_SQL="DROP TABLE IF EXISTS shipment_snapshot, shipment_event, shipment, route_leg, route, location, customer CASCADE;"

if [ ! -f "$SEED" ]; then
  echo "Seed file not found: $SEED" >&2
  exit 2
fi

PSQL_TARGET=""

if [ -n "${DATABASE_URL:-}" ] && [ -z "${PGHOST:-}" ]; then
  PSQL_TARGET="$DATABASE_URL"
fi

if [ -z "$PSQL_TARGET" ] && [ -z "${PGHOST:-}" ]; then
  export PGHOST=postgres
fi

if [ -z "${PGPORT:-}" ]; then
  export PGPORT=5432
fi

if [ -z "${PGDATABASE:-}" ]; then
  export PGDATABASE=shipments
fi

if [ -z "${PGUSER:-}" ]; then
  export PGUSER=shipments
fi

if [ -n "$PSQL_TARGET" ]; then
  echo "Waiting for PostgreSQL from DATABASE_URL..."
  until pg_isready -d "$PSQL_TARGET"; do
    sleep 1
  done
else
  echo "Waiting for PostgreSQL at ${PGHOST}:${PGPORT}/${PGDATABASE}..."
  until pg_isready -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE"; do
    sleep 1
  done
fi

if [ -n "$PSQL_TARGET" ]; then
  printf '%s\n' "$RESET_SQL" | psql "$PSQL_TARGET" -v ON_ERROR_STOP=1
  psql "$PSQL_TARGET" -v ON_ERROR_STOP=1 -f "$MIGRATION"
  psql "$PSQL_TARGET" -v ON_ERROR_STOP=1 -f "$SEED"
  psql "$PSQL_TARGET" -v ON_ERROR_STOP=1 -c "SELECT COUNT(*) AS shipments FROM shipment;"
  psql "$PSQL_TARGET" -v ON_ERROR_STOP=1 -c "CREATE EXTENSION IF NOT EXISTS pg_stat_statements;" || echo "pg_stat_statements extension is not available; continuing without query attribution."
  psql "$PSQL_TARGET" -v ON_ERROR_STOP=1 -c "SELECT pg_stat_statements_reset();" || echo "pg_stat_statements reset is not available; continuing without query attribution."
else
  printf '%s\n' "$RESET_SQL" | psql -v ON_ERROR_STOP=1
  psql -v ON_ERROR_STOP=1 -f "$MIGRATION"
  psql -v ON_ERROR_STOP=1 -f "$SEED"
  psql -v ON_ERROR_STOP=1 -c "SELECT COUNT(*) AS shipments FROM shipment;"
  psql -v ON_ERROR_STOP=1 -c "CREATE EXTENSION IF NOT EXISTS pg_stat_statements;" || echo "pg_stat_statements extension is not available; continuing without query attribution."
  psql -v ON_ERROR_STOP=1 -c "SELECT pg_stat_statements_reset();" || echo "pg_stat_statements reset is not available; continuing without query attribution."
fi
