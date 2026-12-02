BEGIN TRANSACTION;

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC, coworking_backend, coworking_migrator;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC, coworking_backend, coworking_migrator;

DO $$
DECLARE
    v record;
BEGIN
    FOR v IN
        SELECT p.oid::regprocedure AS routine,
               p.prosecdef AND p.prorettype <> 'trigger'::regtype AS api
        FROM pg_proc p
        WHERE p.pronamespace = 'public'::regnamespace
          AND NOT EXISTS (SELECT 1 FROM pg_depend d
                          WHERE d.classid = 'pg_proc'::regclass AND d.objid = p.oid
                            AND d.deptype = 'e')
    LOOP
        EXECUTE format('REVOKE ALL ON ROUTINE %s FROM PUBLIC, coworking_backend, coworking_migrator',
                       v.routine);
        IF v.api THEN
            EXECUTE format('GRANT EXECUTE ON ROUTINE %s TO coworking_backend', v.routine);
        END IF;
    END LOOP;
END
$$;

DO $$
DECLARE
    v_problems text[];
BEGIN
    SELECT array_agg(problem ORDER BY problem) INTO v_problems
    FROM (
        SELECT format('%s isn''t owned by coworking_owner', c.oid::regclass) AS problem
        FROM pg_class c
        WHERE c.relnamespace = 'public'::regnamespace
          AND c.relowner <> 'coworking_owner'::regrole
          AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_class'::regclass
                              AND d.objid = c.oid AND d.deptype = 'e')
        UNION ALL
        SELECT format('routine %s isn''t owned by coworking_owner', p.oid::regprocedure)
        FROM pg_proc p
        WHERE p.pronamespace = 'public'::regnamespace
          AND p.proowner <> 'coworking_owner'::regrole
          AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_proc'::regclass
                              AND d.objid = p.oid AND d.deptype = 'e')
        UNION ALL
        SELECT format('type %s isn''t owned by coworking_owner', t.oid::regtype)
        FROM pg_type t
        WHERE t.typnamespace = 'public'::regnamespace
          AND t.typowner <> 'coworking_owner'::regrole
          AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_type'::regclass
                              AND d.objid = t.oid AND d.deptype = 'e')
          AND NOT (t.typelem <> 0 AND EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_type'::regclass
                              AND d.objid = t.typelem AND d.deptype = 'e'))
        UNION ALL
        SELECT format('routine %s doesn''t fix search_path to pg_catalog, public, pg_temp',
                      p.oid::regprocedure)
        FROM pg_proc p
        WHERE p.pronamespace = 'public'::regnamespace
          AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_proc'::regclass
                              AND d.objid = p.oid AND d.deptype = 'e')
          AND NOT EXISTS (SELECT 1 FROM unnest(p.proconfig) c
                          WHERE c = 'search_path=pg_catalog, public, pg_temp')
        UNION ALL
        SELECT format('trigger function %s isn''t SECURITY DEFINER', p.oid::regprocedure)
        FROM pg_proc p
        WHERE p.pronamespace = 'public'::regnamespace AND NOT p.prosecdef
          AND p.prorettype = 'trigger'::regtype
        UNION ALL
        SELECT format('PUBLIC can run %s', p.oid::regprocedure)
        FROM pg_proc p
        WHERE p.pronamespace = 'public'::regnamespace
          AND has_function_privilege('public', p.oid, 'EXECUTE')
        UNION ALL
        SELECT format('coworking_backend can run %s, which isn''t part of the API',
                      p.oid::regprocedure)
        FROM pg_proc p
        WHERE p.pronamespace = 'public'::regnamespace
          AND (NOT p.prosecdef OR p.prorettype = 'trigger'::regtype)
          AND has_function_privilege('coworking_backend', p.oid, 'EXECUTE')
        UNION ALL
        SELECT format('coworking_backend can''t run %s', p.oid::regprocedure)
        FROM pg_proc p
        WHERE p.pronamespace = 'public'::regnamespace AND p.prosecdef
          AND p.prorettype <> 'trigger'::regtype
          AND NOT has_function_privilege('coworking_backend', p.oid, 'EXECUTE')
        UNION ALL
        SELECT format('coworking_backend has rights on %s', c.oid::regclass)
        FROM pg_class c
        WHERE c.relnamespace = 'public'::regnamespace
          AND ((c.relkind IN ('r', 'p', 'v', 'm', 'f')
                AND (has_table_privilege('coworking_backend', c.oid,
                         'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
                     OR has_any_column_privilege('coworking_backend', c.oid,
                         'SELECT, INSERT, UPDATE, REFERENCES')))
               OR (c.relkind = 'S'
                   AND has_sequence_privilege('coworking_backend', c.oid,
                                              'USAGE, SELECT, UPDATE')))
        UNION ALL
        SELECT format('%s can create objects in public', r)
        FROM unnest(ARRAY['coworking_backend', 'coworking_migrator']) r
        WHERE has_schema_privilege(r, 'public', 'CREATE')
        UNION ALL
        SELECT format('%s can make temporary tables', r)
        FROM unnest(ARRAY['public', 'coworking_backend']) r
        WHERE has_database_privilege(r, current_database(), 'TEMP')
        UNION ALL
        SELECT 'PUBLIC can connect to the database'
        WHERE has_database_privilege('public', current_database(), 'CONNECT')
        UNION ALL
        SELECT format('%s can log in', rolname)
        FROM pg_roles
        WHERE rolname = 'coworking_owner' AND rolcanlogin
        UNION ALL
        SELECT format('%s has a superuser or administration attribute', rolname)
        FROM pg_roles
        WHERE rolname IN ('coworking_owner', 'coworking_backend', 'coworking_migrator')
          AND (rolsuper OR rolcreaterole OR rolcreatedb OR rolreplication OR rolbypassrls)
    ) x;
    IF v_problems IS NOT NULL THEN
        PERFORM raise_rule('grants_check', array_to_string(v_problems, '; '));
    END IF;
END
$$;

COMMIT;
