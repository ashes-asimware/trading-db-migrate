#!/bin/bash
# Runs inside a database container: checks each role's password, then verify.sql.
set -euo pipefail

# The container's own address, because the image skips passwords on localhost.
address=$(hostname -i | awk '{print $1}')

check_login() {
    PGPASSWORD=$2 psql -h "$address" -U "$1" -d trading -XAtqc 'SELECT 1' >/dev/null
    echo "Login works: $1"
}
check_login trading_owner "$TRADING_OWNER_PASSWORD"
check_login trading_app "$TRADING_APP_PASSWORD"
check_login trading_readonly "$TRADING_READONLY_PASSWORD"

label=$(psql -U postgres -d trading -XAtqc "SELECT shobj_description(oid, 'pg_database') FROM pg_database WHERE datname = current_database()")
if [ "$label" != "environment=$TRADING_ENVIRONMENT" ]; then
    echo "Expected environment=$TRADING_ENVIRONMENT but the database says: $label" >&2
    exit 1
fi
psql -X -U postgres -d trading -f /db/sql/verify.sql
version=$(psql -U postgres -d trading -XAtqc 'SHOW server_version')
echo "PostgreSQL $version, $label"
