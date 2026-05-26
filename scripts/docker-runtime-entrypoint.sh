#!/usr/bin/env sh
set -eu

RUNTIME="${RUNTIME:-spring-boot}"
PORT="${PORT:-8080}"
JAVA_OPTS="${JAVA_OPTS:-}"

if [ -z "${SHIPMENT_DB_URL:-}" ] && [ -n "${PGHOST:-}" ]; then
  PGPORT="${PGPORT:-5432}"
  PGDATABASE="${PGDATABASE:-railway}"
  export SHIPMENT_DB_URL="jdbc:postgresql://${PGHOST}:${PGPORT}/${PGDATABASE}"
fi

if [ -z "${SHIPMENT_DB_URL:-}" ] && [ -n "${DATABASE_URL:-}" ]; then
  database_without_scheme="${DATABASE_URL#*://}"
  database_credentials="${database_without_scheme%%@*}"
  database_host_path="${database_without_scheme#*@}"
  database_host_port="${database_host_path%%/*}"
  database_name_query="${database_host_path#*/}"
  database_name="${database_name_query%%\?*}"

  export SHIPMENT_DB_URL="jdbc:postgresql://${database_host_port}/${database_name}"

  if [ "$database_credentials" != "$database_without_scheme" ]; then
    export SHIPMENT_DB_USER="${SHIPMENT_DB_USER:-${database_credentials%%:*}}"
    export SHIPMENT_DB_PASSWORD="${SHIPMENT_DB_PASSWORD:-${database_credentials#*:}}"
  fi
fi

if [ -z "${SHIPMENT_DB_USER:-}" ] && [ -n "${PGUSER:-}" ]; then
  export SHIPMENT_DB_USER="${PGUSER}"
fi

if [ -z "${SHIPMENT_DB_PASSWORD:-}" ] && [ -n "${PGPASSWORD:-}" ]; then
  export SHIPMENT_DB_PASSWORD="${PGPASSWORD}"
fi

if [ -n "${SHIPMENT_DB_URL:-}" ]; then
  export SPRING_DATASOURCE_URL="${SPRING_DATASOURCE_URL:-$SHIPMENT_DB_URL}"
fi

if [ -n "${SHIPMENT_DB_USER:-}" ]; then
  export SPRING_DATASOURCE_USERNAME="${SPRING_DATASOURCE_USERNAME:-$SHIPMENT_DB_USER}"
fi

if [ -n "${SHIPMENT_DB_PASSWORD:-}" ]; then
  export SPRING_DATASOURCE_PASSWORD="${SPRING_DATASOURCE_PASSWORD:-$SHIPMENT_DB_PASSWORD}"
fi

DB_PROPS="-Dshipment.db.url=${SHIPMENT_DB_URL:-jdbc:postgresql://localhost:5432/shipments} -Dshipment.db.user=${SHIPMENT_DB_USER:-shipments} -Dshipment.db.password=${SHIPMENT_DB_PASSWORD:-shipments} -Dshipment.db.pool.max=${SHIPMENT_DB_POOL_MAX:-20} -Dshipment.db.pool.minIdle=${SHIPMENT_DB_POOL_MIN_IDLE:-5} -Dshipment.db.pool.connectionTimeoutMs=${SHIPMENT_DB_POOL_CONNECTION_TIMEOUT_MS:-30000} -Dshipment.db.pool.idleTimeoutMs=${SHIPMENT_DB_POOL_IDLE_TIMEOUT_MS:-600000} -Dshipment.db.pool.maxLifetimeMs=${SHIPMENT_DB_POOL_MAX_LIFETIME_MS:-1800000}"

case "$RUNTIME" in
  spring-boot)
    exec sh -c "exec java ${JAVA_OPTS} -jar /opt/enterprise-runtime-lab/spring-boot.jar --server.port=${PORT}"
    ;;
  embedded-glassfish)
    exec sh -c "exec java ${JAVA_OPTS} ${DB_PROPS} -jar /opt/enterprise-runtime-lab/glassfish/glassfish-embedded-all-${GLASSFISH_EMBEDDED_VERSION}.jar --httpPort=${PORT} /opt/enterprise-runtime-lab/embedded-glassfish.war"
    ;;
  payara-micro)
    exec sh -c "exec java ${JAVA_OPTS} ${DB_PROPS} -jar /opt/enterprise-runtime-lab/payara/payara-micro-${PAYARA_MICRO_VERSION}.jar --port ${PORT} --noCluster --contextroot / --deploy /opt/enterprise-runtime-lab/payara-micro.war"
    ;;
  *)
    echo "Unsupported RUNTIME: $RUNTIME" >&2
    exit 2
    ;;
esac
