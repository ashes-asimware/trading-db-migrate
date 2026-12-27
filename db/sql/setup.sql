-- Creates the trading database and its roles. Creates no tables.
-- Runs automatically in Docker. On a cloud host, run it once with psql as the
-- provider's admin user. It needs CREATEROLE and CREATEDB, not superuser.
--
-- Reads these environment variables: TRADING_ENVIRONMENT (preprod or prod),
-- TRADING_OWNER_PASSWORD, TRADING_APP_PASSWORD, TRADING_READONLY_PASSWORD.
\set ON_ERROR_STOP on
\getenv trading_env TRADING_ENVIRONMENT
\set environment_label 'environment=' :trading_env
\getenv owner_password TRADING_OWNER_PASSWORD
\getenv app_password TRADING_APP_PASSWORD
\getenv readonly_password TRADING_READONLY_PASSWORD

-- trading_owner:    owns the database and every object; runs schema changes.
-- trading_app:      reads and writes data; cannot change the schema.
-- trading_readonly: reads data only (reports, comparisons, the website).
CREATE ROLE trading_owner    LOGIN PASSWORD :'owner_password';
CREATE ROLE trading_app      LOGIN PASSWORD :'app_password';
CREATE ROLE trading_readonly LOGIN PASSWORD :'readonly_password';

-- Lets a non-superuser cloud admin create objects on the owner's behalf.
GRANT trading_owner TO CURRENT_USER WITH INHERIT TRUE, SET TRUE;

-- The builtin C.UTF-8 locale behaves the same on every host and OS version.
-- It sorts by code point, so 'B' sorts before 'a'. Columns that need
-- case-insensitive or language-aware order can use an ICU collation.
CREATE DATABASE trading
    OWNER trading_owner
    TEMPLATE template0
    ENCODING 'UTF8'
    LOCALE_PROVIDER builtin
    BUILTIN_LOCALE 'C.UTF-8'
    LOCALE 'C';

REVOKE ALL ON DATABASE trading FROM PUBLIC;
GRANT CONNECT ON DATABASE trading TO trading_app, trading_readonly;

ALTER DATABASE trading SET timezone = 'UTC';
-- Test code must check this label before it writes anything:
--   SELECT shobj_description(oid, 'pg_database')
--   FROM pg_database WHERE datname = current_database();
COMMENT ON DATABASE trading IS :'environment_label';

\connect trading

-- Applies to everything trading_owner creates later, in any schema.
ALTER DEFAULT PRIVILEGES FOR ROLE trading_owner
    GRANT USAGE ON SCHEMAS TO trading_app, trading_readonly;
ALTER DEFAULT PRIVILEGES FOR ROLE trading_owner
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO trading_app;
ALTER DEFAULT PRIVILEGES FOR ROLE trading_owner
    GRANT USAGE, SELECT ON SEQUENCES TO trading_app;
ALTER DEFAULT PRIVILEGES FOR ROLE trading_owner
    GRANT SELECT ON TABLES TO trading_readonly;
-- Functions and procedures are closed to the read-only role by default,
-- because migrated procedures may write data.
ALTER DEFAULT PRIVILEGES FOR ROLE trading_owner
    REVOKE EXECUTE ON ROUTINES FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE trading_owner
    GRANT EXECUTE ON ROUTINES TO trading_app;
