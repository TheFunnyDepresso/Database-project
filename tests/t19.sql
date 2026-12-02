\set ON_ERROR_STOP 0
BEGIN;
\echo #ACCEPT register
CALL register_user('anna','Anna A',' Anna@X.pl ','+48 600','secret123',NULL,NULL);
SELECT 'user', id_user_account, status, email, password_hash <> 'secret123' FROM user_accounts;
SELECT 'code rows', count(*), max(failed_attempts) FROM one_time_codes;
\echo #REFUSE short password
SAVEPOINT a; CALL register_user('bob','Bob','b@x.pl','1','short',NULL,NULL); ROLLBACK TO a;
\echo #REFUSE duplicate email
SAVEPOINT a; CALL register_user('anna2','A','anna@x.pl','1','secret123',NULL,NULL); ROLLBACK TO a;
DO $$ DECLARE c text; ok boolean; BEGIN
  CALL request_verification_code('anna@x.pl', c);
  CALL verify_email('anna@x.pl', '000000', ok); RAISE NOTICE 'wrong code verified: %', ok;
  CALL verify_email('anna@x.pl', c, ok); RAISE NOTICE 'right code verified: %', ok;
  CALL verify_email('anna@x.pl', c, ok); RAISE NOTICE 'code used twice: %', ok;
END $$;
SELECT 'status', status FROM user_accounts;
SELECT 'attempts kept', failed_attempts, used_at IS NOT NULL FROM one_time_codes ORDER BY id_one_time_code;
\echo #ACCEPT log in and session
DO $$ DECLARE t text; BEGIN
  CALL log_in('anna','secret123',t); RAISE NOTICE 'token length %', length(t);
  RAISE NOTICE 'session user %', start_user_session(t);
  CALL change_profile(t, 'Anna B', '+48 700');
  CALL log_out(t);
  BEGIN PERFORM start_user_session(t); RAISE NOTICE 'NOT REFUSED'; EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'after log out: %', SQLERRM; END;
END $$;
SELECT 'profile', full_name, phone_number FROM user_accounts;
\echo #REFUSE wrong password
SAVEPOINT a; CALL log_in('anna','wrongpass',NULL); ROLLBACK TO a;
\echo #ACCEPT password reset and five wrong tries
DO $$ DECLARE c text; ok boolean; t text; BEGIN
  CALL log_in('anna','secret123',t);
  CALL request_password_reset('anna@x.pl', c);
  FOR i IN 1..5 LOOP CALL reset_password('anna@x.pl','999999','newsecret1',ok); END LOOP;
  CALL reset_password('anna@x.pl', c, 'newsecret1', ok); RAISE NOTICE 'right code after 5 wrong tries: %', ok;
  CALL request_password_reset('anna@x.pl', c);
  CALL reset_password('anna@x.pl', c, 'newsecret1', ok); RAISE NOTICE 'new code works: %', ok;
  BEGIN PERFORM start_user_session(t); RAISE NOTICE 'NOT REFUSED'; EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'old session after reset: %', SQLERRM; END;
  CALL log_in('anna','newsecret1',t); RAISE NOTICE 'log in with new password ok';
END $$;
\echo #ACCEPT unknown email gets no code
DO $$ DECLARE c text; BEGIN CALL request_password_reset('nobody@x.pl', c); RAISE NOTICE 'code %', coalesce(c,'none'); END $$;
\echo #ACCEPT staff log in
INSERT INTO staff_members(name,email,bank_account_number,employed_from,password_hash) VALUES ('S','s@x.pl','\x00','2026-01-01',crypt('staffpass1',gen_salt('bf')));
DO $$ DECLARE t text; BEGIN CALL staff_log_in(' S@x.pl','staffpass1',t); RAISE NOTICE 'staff session %', start_staff_session(t); CALL staff_log_out(t); END $$;
ROLLBACK;
