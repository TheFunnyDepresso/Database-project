\set ON_ERROR_STOP 0
\set VERBOSITY terse
\c - coworking_backend
\echo ### backend session
SELECT current_user;
SHOW statement_timeout;
SHOW idle_in_transaction_session_timeout;
SELECT schema_version();
CALL register_user('anna','Anna','anna@x.pl','+48 1','secret123',NULL,NULL) \gset anna_
CALL verify_email('anna@x.pl', :'anna_p_code', NULL);
CALL log_in('anna','secret123',NULL) \gset a_
SELECT username, status FROM my_profile(:'a_p_token');
SELECT count(*) AS buildings FROM list_buildings();
CALL run_jobs(NULL);
\echo #REFUSE reading a table
SELECT * FROM user_accounts;
\echo #REFUSE adding a row
INSERT INTO settings (code, value, description) VALUES ('x', '1 day', 'x');
\echo #REFUSE changing a row
UPDATE clients SET token_balance = 1000;
\echo #REFUSE reading schema_versions directly
SELECT * FROM schema_versions;
\echo #REFUSE a helper function
SELECT setting('repeat_grace');
\echo #REFUSE raise_rule
SELECT raise_rule('x', 'y');
\echo #REFUSE a pgcrypto function
SELECT gen_random_bytes(4);
\echo #REFUSE creating a table
CREATE TABLE public.x (i integer);
\echo #REFUSE a temporary table
CREATE TEMP TABLE y (i integer);
\echo #REFUSE becoming the owner
SET ROLE coworking_owner;
\c - coworking_migrator
\echo ### migrator session without the owner role
SELECT current_user;
\echo #REFUSE creating a table without the owner role
CREATE TABLE public.x (i integer);
\echo #REFUSE reading a table without the owner role
SELECT count(*) FROM settings;
SET ROLE coworking_owner;
SELECT count(*) > 0 AS owner_reads FROM settings;
RESET ROLE;
\c - postgres
\echo ### grants check
\echo #REFUSE a routine owned by another role
CREATE FUNCTION public.stray() RETURNS integer LANGUAGE sql AS 'SELECT 1';
SET ROLE coworking_owner;
\ir ../grants.sql
RESET ROLE;
DROP FUNCTION public.stray();
\echo #REFUSE an administration attribute
ALTER ROLE coworking_backend CREATEDB;
SET ROLE coworking_owner;
\ir ../grants.sql
RESET ROLE;
ALTER ROLE coworking_backend NOCREATEDB;
\echo ### a table grant is taken back by running grants.sql again
GRANT SELECT ON user_accounts TO coworking_backend;
SET ROLE coworking_owner;
\ir ../grants.sql
RESET ROLE;
SELECT has_table_privilege('coworking_backend', 'user_accounts', 'SELECT') AS backend_reads;
