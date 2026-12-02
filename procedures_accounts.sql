BEGIN TRANSACTION;

-- Signs a new user up: creates their client and an unverified account with a hashed password, and returns
-- the email verification code to send.
CREATE PROCEDURE register_user(p_username text, p_full_name text, p_email text, p_phone_number text,
                               p_password text, INOUT p_id_user_account bigint DEFAULT NULL,
                               INOUT p_code text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_id_client bigint;
BEGIN
    IF length(p_password) < 8 THEN
        PERFORM raise_rule('password_length', 'a password has at least 8 characters');
    END IF;
    INSERT INTO clients DEFAULT VALUES RETURNING id_client INTO v_id_client;
    INSERT INTO user_accounts (id_client, username, full_name, email, phone_number, password_hash)
    VALUES (v_id_client, p_username, p_full_name, btrim(p_email), p_phone_number, crypt(p_password,
        gen_salt('bf')))
    RETURNING id_user_account INTO p_id_user_account;
    p_code := new_code();
    INSERT INTO one_time_codes (id_user_account, purpose, code_hash, expires_at)
    VALUES (p_id_user_account, 'email_verification', crypt(p_code, gen_salt('bf')),
            now() + setting('verification_code_lifetime'));
END $$;

-- Sends a fresh verification code to an unverified account; older codes stop working.
CREATE PROCEDURE request_verification_code(p_email text, INOUT p_code text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_id bigint;
BEGIN
    SELECT id_user_account INTO v_id FROM user_accounts
    WHERE lower(btrim(email)) = lower(btrim(p_email)) AND status = 'unverified';
    IF NOT FOUND THEN
        p_code := NULL;
        RETURN;
    END IF;
    p_code := new_code();
    INSERT INTO one_time_codes (id_user_account, purpose, code_hash, expires_at)
    VALUES (v_id, 'email_verification', crypt(p_code, gen_salt('bf')),
        now() + setting('verification_code_lifetime'));
END $$;

-- Activates an account when the newest verification code is right. Five wrong tries lock the code.
CREATE PROCEDURE verify_email(p_email text, p_code text, INOUT p_verified boolean DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_id bigint := use_code(p_email, 'email_verification', p_code);
BEGIN
    p_verified := v_id IS NOT NULL;
    IF p_verified THEN
        UPDATE user_accounts SET status = 'active' WHERE id_user_account = v_id AND status = 'unverified';
    END IF;
END $$;

-- Makes a password reset code for an active account, to be emailed by the backend.
CREATE PROCEDURE request_password_reset(p_email text, INOUT p_code text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_id bigint;
BEGIN
    SELECT id_user_account INTO v_id FROM user_accounts
    WHERE lower(btrim(email)) = lower(btrim(p_email)) AND status = 'active';
    IF NOT FOUND THEN
        p_code := NULL;
        RETURN;
    END IF;
    p_code := new_code();
    INSERT INTO one_time_codes (id_user_account, purpose, code_hash, expires_at)
    VALUES (v_id, 'password_reset', crypt(p_code, gen_salt('bf')), now() + setting('reset_code_lifetime'));
END $$;

-- Sets a new password when the reset code is right, and logs the user out everywhere.
CREATE PROCEDURE reset_password(p_email text, p_code text, p_new_password text,
    INOUT p_reset boolean DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_id bigint;
BEGIN
    IF length(p_new_password) < 8 THEN
        PERFORM raise_rule('password_length', 'a password has at least 8 characters');
    END IF;
    v_id := use_code(p_email, 'password_reset', p_code);
    p_reset := v_id IS NOT NULL;
    IF p_reset THEN
        UPDATE user_accounts SET password_hash = crypt(p_new_password,
            gen_salt('bf')) WHERE id_user_account = v_id;
        UPDATE user_sessions SET revoked_at = now() WHERE id_user_account = v_id AND revoked_at IS NULL;
    END IF;
END $$;

-- Checks a username and password and starts a user session, returning its token.
CREATE PROCEDURE log_in(p_username text, p_password text, INOUT p_token text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user user_accounts%ROWTYPE;
BEGIN
    SELECT * INTO v_user FROM user_accounts WHERE username = p_username;
    IF NOT FOUND OR crypt(p_password, v_user.password_hash) <> v_user.password_hash THEN
        PERFORM raise_rule('log_in', 'the username or password is wrong');
    END IF;
    IF v_user.status = 'blocked' THEN
        PERFORM raise_rule('account_may_act', 'a blocked account can''t log in');
    END IF;
    p_token := new_token();
    INSERT INTO user_sessions (id_user_account, token_hash, issued_at, expires_at)
    VALUES (v_user.id_user_account, token_hash(p_token), now(), now() + setting('user_session_lifetime'));
END $$;

-- Ends the user session the token belongs to.
CREATE PROCEDURE log_out(p_token text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    UPDATE user_sessions SET revoked_at = now() WHERE token_hash = token_hash(p_token) AND revoked_at IS NULL;
END $$;

-- Lets a user change their full name and phone number.
CREATE PROCEDURE change_profile(p_token text, p_full_name text, p_phone_number text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    UPDATE user_accounts SET full_name = p_full_name,
        phone_number = p_phone_number WHERE id_user_account = v_user;
END $$;

-- Changes a user's password after checking the old one, and ends their other sessions.
CREATE PROCEDURE change_password(p_token text, p_old_password text, p_new_password text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_hash text := (SELECT password_hash FROM user_accounts WHERE id_user_account = v_user);
BEGIN
    IF crypt(p_old_password, v_hash) <> v_hash THEN
        PERFORM raise_rule('log_in', 'the old password is wrong');
    END IF;
    IF length(p_new_password) < 8 THEN
        PERFORM raise_rule('password_length', 'a password has at least 8 characters');
    END IF;
    UPDATE user_accounts SET password_hash = crypt(p_new_password,
        gen_salt('bf')) WHERE id_user_account = v_user;
    UPDATE user_sessions SET revoked_at = now()
    WHERE id_user_account = v_user AND revoked_at IS NULL AND token_hash <> token_hash(p_token);
END $$;

-- Checks an employed staff member's email and password and starts a staff session.
CREATE PROCEDURE staff_log_in(p_email text, p_password text, INOUT p_token text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff staff_members%ROWTYPE;
BEGIN
    SELECT * INTO v_staff FROM staff_members WHERE lower(btrim(email)) = lower(btrim(p_email));
    IF NOT FOUND OR crypt(p_password, v_staff.password_hash) <> v_staff.password_hash THEN
        PERFORM raise_rule('log_in', 'the email or password is wrong');
    END IF;
    IF NOT staff_employed(v_staff.id_staff_member, current_date) THEN
        PERFORM raise_rule('account_may_act', 'the staff member isn''t employed now');
    END IF;
    p_token := new_token();
    INSERT INTO staff_sessions (id_staff_member, token_hash, issued_at, expires_at)
    VALUES (v_staff.id_staff_member, token_hash(p_token), now(), now() + setting('staff_session_lifetime'));
END $$;

-- Ends the staff session the token belongs to.
CREATE PROCEDURE staff_log_out(p_token text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    UPDATE staff_sessions SET revoked_at = now() WHERE token_hash = token_hash(p_token)
        AND revoked_at IS NULL;
END $$;

-- Changes a staff member's own password and ends their other sessions.
CREATE PROCEDURE change_staff_password(p_token text, p_old_password text, p_new_password text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
    v_hash text := (SELECT password_hash FROM staff_members WHERE id_staff_member = v_staff);
BEGIN
    IF crypt(p_old_password, v_hash) <> v_hash THEN
        PERFORM raise_rule('log_in', 'the old password is wrong');
    END IF;
    IF length(p_new_password) < 8 THEN
        PERFORM raise_rule('password_length', 'a password has at least 8 characters');
    END IF;
    UPDATE staff_members SET password_hash = crypt(p_new_password,
        gen_salt('bf')) WHERE id_staff_member = v_staff;
    UPDATE staff_sessions SET revoked_at = now()
    WHERE id_staff_member = v_staff AND revoked_at IS NULL AND token_hash <> token_hash(p_token);
END $$;

COMMIT;
