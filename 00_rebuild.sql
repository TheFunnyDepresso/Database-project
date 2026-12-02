BEGIN;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'coworking_owner') THEN
        CREATE ROLE coworking_owner NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'coworking_backend') THEN
        CREATE ROLE coworking_backend LOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'coworking_migrator') THEN
        CREATE ROLE coworking_migrator LOGIN;
    END IF;
END
$$;

ALTER ROLE coworking_owner NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
ALTER ROLE coworking_migrator LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS
    NOINHERIT;
ALTER ROLE coworking_backend LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS
    CONNECTION LIMIT 50;

REVOKE coworking_owner FROM coworking_migrator;
GRANT coworking_owner TO coworking_migrator;

DROP SCHEMA IF EXISTS public CASCADE;
CREATE SCHEMA public AUTHORIZATION coworking_owner;

REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO coworking_backend;

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;
CREATE EXTENSION IF NOT EXISTS pgcrypto   WITH SCHEMA public;

REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO coworking_owner;

DO $$
BEGIN
    EXECUTE format('ALTER DATABASE %I SET timezone = %L', current_database(), 'UTC');
    EXECUTE format('REVOKE ALL ON DATABASE %I FROM PUBLIC, coworking_backend, coworking_migrator',
                   current_database());
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO coworking_backend, coworking_migrator',
                   current_database());
END
$$;

ALTER ROLE coworking_backend  SET timezone = 'UTC';
ALTER ROLE coworking_migrator SET timezone = 'UTC';
ALTER ROLE coworking_backend  SET search_path = public, pg_catalog;
ALTER ROLE coworking_migrator SET search_path = public, pg_catalog;
ALTER ROLE coworking_backend  SET statement_timeout = '30s';
ALTER ROLE coworking_backend  SET idle_in_transaction_session_timeout = '60s';

ALTER DEFAULT PRIVILEGES FOR ROLE coworking_owner REVOKE EXECUTE ON ROUTINES FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE coworking_owner REVOKE USAGE ON TYPES FROM PUBLIC;

COMMIT;
