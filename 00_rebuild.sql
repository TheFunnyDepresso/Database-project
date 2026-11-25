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

GRANT coworking_owner TO coworking_migrator;

DROP SCHEMA IF EXISTS public CASCADE;
CREATE SCHEMA public AUTHORIZATION coworking_owner;

REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO coworking_backend;
GRANT USAGE, CREATE ON SCHEMA public TO coworking_migrator;

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;
CREATE EXTENSION IF NOT EXISTS pgcrypto   WITH SCHEMA public;

DO $$
BEGIN
    EXECUTE format('ALTER DATABASE %I SET timezone = %L', current_database(), 'UTC');
END
$$;

ALTER ROLE coworking_backend  SET timezone = 'UTC';
ALTER ROLE coworking_migrator SET timezone = 'UTC';
ALTER ROLE coworking_backend  SET search_path = public, pg_catalog;
ALTER ROLE coworking_migrator SET search_path = public, pg_catalog;

ALTER DEFAULT PRIVILEGES FOR ROLE coworking_owner REVOKE EXECUTE ON ROUTINES FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE coworking_owner REVOKE USAGE ON TYPES FROM PUBLIC;

COMMIT;
