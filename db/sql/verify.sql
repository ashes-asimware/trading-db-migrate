-- Checks the database settings, then runs a small create/read/update/delete
-- test as each role. Everything is rolled back, so it is safe on prod too.
-- Run as the admin user, connected to the trading database.
\set ON_ERROR_STOP on
\set QUIET on
SET client_min_messages = warning;
BEGIN;

DO $$
BEGIN
    ASSERT current_setting('server_version_num')::int / 10000 = 18, 'expected PostgreSQL 18';
    ASSERT current_setting('server_encoding') = 'UTF8', 'expected UTF8 encoding';
    ASSERT current_setting('TimeZone') = 'UTC', 'expected UTC time zone';
    ASSERT (SELECT shobj_description(oid, 'pg_database') IN ('environment=preprod', 'environment=prod')
            FROM pg_database WHERE datname = current_database()), 'environment label is missing or wrong';
    ASSERT (SELECT datlocprovider = 'b' AND datlocale = 'C.UTF-8'
            FROM pg_database WHERE datname = current_database()), 'unexpected locale';
    ASSERT NOT EXISTS (SELECT FROM pg_roles
                       WHERE rolname LIKE 'trading\_%'
                         AND (rolsuper OR rolcreaterole OR rolcreatedb)), 'a trading role has admin rights';
END $$;

SET LOCAL ROLE trading_owner;
CREATE SCHEMA setup_check;
CREATE TABLE setup_check.item (
    id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name   text NOT NULL,
    amount numeric(19, 4) NOT NULL
);
CREATE FUNCTION setup_check.item_count() RETURNS bigint
    LANGUAGE sql AS 'SELECT count(*) FROM setup_check.item';

SET LOCAL ROLE trading_app;
DO $$
BEGIN
    INSERT INTO setup_check.item (name, amount) VALUES ('test', 1.2345), ('other', 2);
    UPDATE setup_check.item SET amount = 9.8765 WHERE name = 'test';
    ASSERT (SELECT amount FROM setup_check.item WHERE name = 'test') = 9.8765, 'update failed';
    DELETE FROM setup_check.item WHERE name = 'other';
    ASSERT setup_check.item_count() = 1, 'delete failed';
    BEGIN
        CREATE TABLE setup_check.not_allowed (id int);
        RAISE EXCEPTION 'trading_app can create tables';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END $$;

SET LOCAL ROLE trading_readonly;
DO $$
BEGIN
    ASSERT (SELECT count(*) FROM setup_check.item) = 1, 'trading_readonly cannot read';
    BEGIN
        INSERT INTO setup_check.item (name, amount) VALUES ('no', 0);
        RAISE EXCEPTION 'trading_readonly can write';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
        PERFORM setup_check.item_count();
        RAISE EXCEPTION 'trading_readonly can run functions';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
END $$;

ROLLBACK;
\echo Settings, permissions and create/read/update/delete checks passed.
