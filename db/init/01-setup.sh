#!/bin/bash
# Runs once, when a container starts with an empty data volume.
# setup.sql reads the environment name and passwords from the environment.
set -e
psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d postgres -f /db/sql/setup.sql

# Query statistics for every database on this server. Kept out of setup.sql and
# the trading database because creating it needs superuser rights, which would
# stop dumps from restoring on some cloud hosts.
psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d postgres -c 'CREATE EXTENSION pg_stat_statements'
