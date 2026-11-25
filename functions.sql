BEGIN TRANSACTION;

CREATE FUNCTION raise_rule(p_rule text, p_detail text) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    RAISE EXCEPTION '%: %', p_rule, p_detail USING ERRCODE = 'integrity_constraint_violation';
END $$;

CREATE FUNCTION check_client_subtype(p_id_client bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_count integer;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM clients WHERE id_client = p_id_client) THEN
        RETURN;
    END IF;
    SELECT (SELECT count(*) FROM user_accounts WHERE id_client = p_id_client)
         + (SELECT count(*) FROM companies WHERE id_client = p_id_client)
    INTO v_count;
    IF v_count <> 1 THEN
        PERFORM raise_rule('one_subtype_per_client',
            format('client %s has %s user accounts and companies, needs exactly 1', p_id_client, v_count));
    END IF;
END $$;

CREATE FUNCTION check_reservation_subtype(p_id_reservation bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_count integer;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM reservations WHERE id_reservation = p_id_reservation) THEN
        RETURN;
    END IF;
    SELECT (SELECT count(*) FROM single_reservations WHERE id_reservation = p_id_reservation)
         + (SELECT count(*) FROM periodic_reservations WHERE id_reservation = p_id_reservation)
    INTO v_count;
    IF v_count <> 1 THEN
        PERFORM raise_rule('one_subtype_per_reservation',
            format('reservation %s has %s single and periodic rows, needs exactly 1', p_id_reservation,
                v_count));
    END IF;
END $$;

CREATE FUNCTION check_request_subtype(p_id_request bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_count integer;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM requests WHERE id_request = p_id_request) THEN
        RETURN;
    END IF;
    SELECT (SELECT count(*) FROM reservation_requests WHERE id_request = p_id_request)
         + (SELECT count(*) FROM access_requests WHERE id_request = p_id_request)
    INTO v_count;
    IF v_count <> 1 THEN
        PERFORM raise_rule('one_subtype_per_request',
            format('request %s has %s reservation and access requests, needs exactly 1', p_id_request,
                v_count));
    END IF;
END $$;

CREATE FUNCTION check_invoice_items(p_id_invoice bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM invoices WHERE id_invoice = p_id_invoice)
       AND NOT EXISTS (SELECT 1 FROM invoice_items WHERE id_invoice = p_id_invoice) THEN
        PERFORM raise_rule('invoice_has_items', format('invoice %s has no items', p_id_invoice));
    END IF;
END $$;

CREATE FUNCTION owner_role() RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT id_company_role FROM company_roles WHERE name = 'owner';
$$;

CREATE FUNCTION membership_has_owner_role(p_id_membership bigint) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT EXISTS (SELECT 1 FROM membership_roles
                   WHERE id_membership = p_id_membership AND id_company_role = owner_role());
$$;

CREATE FUNCTION check_company_owner(p_id_company bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_moment timestamptz;
BEGIN
    PERFORM 1 FROM companies WHERE id_company = p_id_company FOR UPDATE;
    IF NOT FOUND THEN
        RETURN;
    END IF;
    FOR v_moment IN
        SELECT now()
        UNION SELECT mr.effective_at FROM membership_roles mr
              JOIN memberships m ON m.id_membership = mr.id_membership
              WHERE m.id_company = p_id_company AND mr.effective_at > now()
        UNION SELECT m.joined_on::timestamptz FROM memberships m
              WHERE m.id_company = p_id_company AND m.joined_on::timestamptz > now()
        UNION SELECT m.removed_on::timestamptz FROM memberships m
              WHERE m.id_company = p_id_company AND m.removed_on::timestamptz > now()
    LOOP
        IF NOT EXISTS (
            SELECT 1 FROM memberships m
            WHERE m.id_company = p_id_company
              AND m.joined_on <= v_moment::date
              AND (m.removed_on IS NULL OR m.removed_on > v_moment::date)
              AND (SELECT mr.id_company_role FROM membership_roles mr
                   WHERE mr.id_membership = m.id_membership AND mr.effective_at <= v_moment
                   ORDER BY mr.effective_at DESC LIMIT 1) = owner_role()
        ) THEN
            PERFORM raise_rule('one_owner_per_company',
                format('company %s would have no owner at %s', p_id_company, v_moment));
        END IF;
    END LOOP;
END $$;

CREATE FUNCTION system_admin_role() RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT id_staff_role FROM staff_roles WHERE name = 'system admin';
$$;

CREATE FUNCTION check_system_admin() RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_role bigint := system_admin_role();
    v_moment timestamptz;
BEGIN
    IF v_role IS NULL THEN
        RETURN;
    END IF;
    PERFORM 1 FROM staff_roles WHERE id_staff_role = v_role FOR UPDATE;
    FOR v_moment IN
        SELECT now()
        UNION SELECT a.starts_at FROM staff_role_assignments a
              WHERE a.id_staff_role = v_role AND a.starts_at > now()
        UNION SELECT a.ends_at FROM staff_role_assignments a
              WHERE a.id_staff_role = v_role AND a.ends_at > now()
        UNION SELECT s.employed_from::timestamptz FROM staff_members s
              JOIN staff_role_assignments a ON a.id_staff_member = s.id_staff_member
              WHERE a.id_staff_role = v_role AND s.employed_from::timestamptz > now()
        UNION SELECT (s.employed_until + 1)::timestamptz FROM staff_members s
              JOIN staff_role_assignments a ON a.id_staff_member = s.id_staff_member
              WHERE a.id_staff_role = v_role AND (s.employed_until + 1)::timestamptz > now()
    LOOP
        IF NOT EXISTS (
            SELECT 1 FROM staff_role_assignments a
            JOIN staff_members s ON s.id_staff_member = a.id_staff_member
            WHERE a.id_staff_role = v_role
              AND a.starts_at <= v_moment AND (a.ends_at IS NULL OR a.ends_at > v_moment)
              AND s.employed_from::timestamptz <= v_moment
              AND (s.employed_until IS NULL OR (s.employed_until + 1)::timestamptz > v_moment)
        ) THEN
            PERFORM raise_rule('one_system_admin', format('no system admin at %s', v_moment));
        END IF;
    END LOOP;
END $$;

CREATE FUNCTION check_currency_prices(p_id_currency character(3)) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_tier text;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM currencies WHERE id_currency = p_id_currency
                   AND (retired_on IS NULL OR retired_on > current_date)) THEN
        RETURN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM token_prices WHERE id_currency = p_id_currency
        AND valid_from <= current_date) THEN
        PERFORM raise_rule('currency_has_prices', format('currency %s has no token price', p_id_currency));
    END IF;
    SELECT t.name INTO v_tier FROM tiers t
    WHERE (t.retired_on IS NULL OR t.retired_on > current_date)
      AND NOT EXISTS (SELECT 1 FROM tier_prices p WHERE p.id_tier = t.id_tier
          AND p.id_currency = p_id_currency
                      AND p.valid_from <= current_date)
    LIMIT 1;
    IF FOUND THEN
        PERFORM raise_rule('currency_has_prices',
            format('currency %s has no price for tier %s', p_id_currency, v_tier));
    END IF;
END $$;

CREATE FUNCTION check_tier_prices(p_id_tier bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_currency character(3);
BEGIN
    IF NOT EXISTS (SELECT 1 FROM tiers WHERE id_tier = p_id_tier
                   AND (retired_on IS NULL OR retired_on > current_date)) THEN
        RETURN;
    END IF;
    SELECT c.id_currency INTO v_currency FROM currencies c
    WHERE (c.retired_on IS NULL OR c.retired_on > current_date)
      AND NOT EXISTS (SELECT 1 FROM tier_prices p WHERE p.id_tier = p_id_tier
          AND p.id_currency = c.id_currency
                      AND p.valid_from <= current_date)
    LIMIT 1;
    IF FOUND THEN
        PERFORM raise_rule('tier_has_prices', format('tier %s has no price in %s', p_id_tier, v_currency));
    END IF;
END $$;

CREATE FUNCTION space_time_zone(p_id_space bigint) RETURNS text
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT b.time_zone FROM spaces s
    JOIN rooms r ON r.id_room = s.id_room
    JOIN floors f ON f.id_floor = r.id_floor
    JOIN buildings b ON b.id_building = f.id_building
    WHERE s.id_space = p_id_space;
$$;

CREATE FUNCTION reservation_space(p_id_reservation bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT coalesce((SELECT id_space FROM single_reservations WHERE id_reservation = p_id_reservation),
                    (SELECT id_space FROM periodic_reservations WHERE id_reservation = p_id_reservation));
$$;

CREATE FUNCTION space_retired_on(p_id_space bigint) RETURNS date
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT least(s.retired_on, r.retired_on, f.retired_on, b.retired_on)
    FROM spaces s JOIN rooms r ON r.id_room = s.id_room JOIN floors f ON f.id_floor = r.id_floor
    JOIN buildings b ON b.id_building = f.id_building
    WHERE s.id_space = p_id_space;
$$;

CREATE FUNCTION space_token_cost(p_id_space bigint, p_on date) RETURNS integer
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT tokens_per_minute FROM space_token_costs
    WHERE id_space = p_id_space AND valid_from <= p_on
    ORDER BY valid_from DESC LIMIT 1;
$$;

CREATE FUNCTION space_building(p_id_space bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT f.id_building FROM spaces s
    JOIN rooms r ON r.id_room = s.id_room
    JOIN floors f ON f.id_floor = r.id_floor
    WHERE s.id_space = p_id_space;
$$;

CREATE FUNCTION client_company(p_id_client bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT id_company FROM companies WHERE id_client = p_id_client;
$$;

CREATE FUNCTION membership_current(p_id_membership bigint, p_on date) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT EXISTS (SELECT 1 FROM memberships WHERE id_membership = p_id_membership
                   AND joined_on <= p_on AND (removed_on IS NULL OR removed_on > p_on));
$$;

CREATE FUNCTION membership_role_at(p_id_membership bigint, p_at timestamptz) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT id_company_role FROM membership_roles
    WHERE id_membership = p_id_membership AND effective_at <= p_at
    ORDER BY effective_at DESC LIMIT 1;
$$;

CREATE FUNCTION company_role_has_permission(p_id_company_role bigint, p_code text) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    WITH RECURSIVE held AS (
        SELECT id_company_role, id_inherits_from_company_role FROM company_roles
        WHERE id_company_role = p_id_company_role
        UNION
        SELECT r.id_company_role, r.id_inherits_from_company_role FROM company_roles r
        JOIN held h ON r.id_company_role = h.id_inherits_from_company_role
    )
    SELECT EXISTS (SELECT 1 FROM held h
                   JOIN company_role_permissions rp ON rp.id_company_role = h.id_company_role
                   JOIN company_permissions p ON p.id_company_permission = rp.id_company_permission
                   WHERE p.code = p_code);
$$;

CREATE FUNCTION on_period_grid(p_subscription_start timestamptz, p_period_length interval, p_at timestamptz)
RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT p_at >= p_subscription_start
       AND mod(extract(epoch FROM p_at - p_subscription_start), extract(epoch FROM p_period_length)) = 0;
$$;

CREATE FUNCTION booking_problem(p_id_space bigint, p_starts_at timestamptz, p_ends_at timestamptz,
                                p_id_single bigint, p_id_periodic bigint, OUT rule text, OUT detail text)
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_tz text := space_time_zone(p_id_space);
    v_building bigint := space_building(p_id_space);
    v_day date := (p_starts_at AT TIME ZONE v_tz)::date;
    v_from time := (p_starts_at AT TIME ZONE v_tz)::time;
    v_to time := (p_ends_at AT TIME ZONE v_tz)::time;
    v_hours opening_hours%ROWTYPE;
BEGIN
    IF p_starts_at < now() THEN
        rule := 'booking_in_future';
        detail := 'a booking starts in the future';
        RETURN;
    END IF;
    IF space_retired_on(p_id_space) <= v_day THEN
        rule := 'space_not_retired';
        detail := format('space %s is retired by %s', p_id_space, v_day);
        RETURN;
    END IF;
    IF ((p_ends_at - interval '1 second') AT TIME ZONE v_tz)::date <> v_day THEN
        rule := 'booking_within_hours';
        detail := 'a booking can''t cross midnight';
        RETURN;
    END IF;
    IF v_to = '00:00' THEN
        v_to := '24:00';
    END IF;
    SELECT * INTO v_hours FROM opening_hours
    WHERE id_building = v_building AND weekday = extract(isodow FROM v_day) AND valid_from <= v_day
    ORDER BY valid_from DESC LIMIT 1;
    IF NOT FOUND OR v_from < v_hours.opens_at OR v_to > v_hours.closes_at THEN
        rule := 'booking_within_hours';
        detail := format('space %s is not open then on %s', p_id_space, v_day);
        RETURN;
    END IF;
    IF EXISTS (SELECT 1 FROM closed_days WHERE id_building = v_building AND closed_on = v_day) THEN
        rule := 'booking_within_hours';
        detail := format('the building is closed on %s', v_day);
        RETURN;
    END IF;
    IF EXISTS (SELECT 1 FROM out_of_order_periods o WHERE o.id_space = p_id_space
               AND tstzrange(o.starts_at, o.ends_at) && tstzrange(p_starts_at, p_ends_at)) THEN
        rule := 'booking_not_out_of_order';
        detail := format('space %s is out of order then', p_id_space);
        RETURN;
    END IF;
    IF EXISTS (SELECT 1 FROM single_reservations s
               WHERE s.id_space = p_id_space AND s.status IN ('confirmed', 'unpaid')
                 AND s.id_single_reservation IS DISTINCT FROM p_id_single
                 AND tstzrange(s.starts_at, s.ends_at) && tstzrange(p_starts_at, p_ends_at)) THEN
        rule := 'no_booking_overlap';
        detail := format('space %s is already booked then', p_id_space);
        RETURN;
    END IF;
    IF EXISTS (SELECT 1 FROM periodic_reservations p
               WHERE p.id_space = p_id_space AND p.status <> 'ended'
                 AND p.id_periodic_reservation IS DISTINCT FROM p_id_periodic
                 AND p.weekday = extract(isodow FROM v_day)
                 AND p.starts_on <= v_day AND (p.ends_on IS NULL OR p.ends_on >= v_day)
                 AND p.start_time < v_to AND p.end_time > v_from
                 AND NOT EXISTS (SELECT 1 FROM single_reservations c
                                 WHERE c.id_periodic_reservation = p.id_periodic_reservation
                                   AND c.status IN ('cancelled', 'expired')
                                   AND c.starts_at < p_ends_at AND c.ends_at > p_starts_at)) THEN
        rule := 'no_booking_overlap';
        detail := format('space %s is held by a periodic reservation then', p_id_space);
        RETURN;
    END IF;
END $$;

CREATE FUNCTION check_single_booking(p_id_space bigint, p_starts_at timestamptz, p_ends_at timestamptz,
                                     p_id_single bigint, p_id_periodic bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_problem record;
BEGIN
    PERFORM 1 FROM spaces WHERE id_space = p_id_space FOR UPDATE;
    SELECT * INTO v_problem FROM booking_problem(p_id_space, p_starts_at, p_ends_at, p_id_single,
        p_id_periodic);
    IF v_problem.rule IS NOT NULL THEN
        PERFORM raise_rule(v_problem.rule, v_problem.detail);
    END IF;
END $$;

CREATE FUNCTION period_at(p_id_client bigint, p_at timestamptz) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT p.id_subscription_period
    FROM subscriptions sub
    JOIN subscription_periods p ON p.id_subscription = sub.id_subscription
    WHERE sub.id_client = p_id_client
      AND sub.starts_at <= p_at AND (sub.ends_at IS NULL OR sub.ends_at > p_at)
      AND p.starts_at <= p_at AND p_at < p.starts_at + sub.period_length;
$$;

CREATE FUNCTION booking_period(p_id_single bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT period_at(r.id_client, s.starts_at)
    FROM single_reservations s JOIN reservations r ON r.id_reservation = s.id_reservation
    WHERE s.id_single_reservation = p_id_single;
$$;

CREATE FUNCTION take_allowance(p_id_client bigint, p_at timestamptz, p_amount integer, p_id_single bigint)
RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_period bigint;
BEGIN
    IF p_amount = 0 THEN
        RETURN;
    END IF;
    v_period := period_at(p_id_client, p_at);
    IF v_period IS NULL THEN
        PERFORM raise_rule('allowance_from_period',
            format('single %s uses allowance but no paid period contains its start', p_id_single));
    END IF;
    UPDATE subscription_periods SET allowance_left = allowance_left - p_amount
    WHERE id_subscription_period = v_period;
END $$;

CREATE FUNCTION currency_retired(p_id_currency character(3), p_on date) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT EXISTS (SELECT 1 FROM currencies WHERE id_currency = p_id_currency
                   AND retired_on IS NOT NULL AND retired_on <= p_on);
$$;

CREATE FUNCTION payment_client(p_id_payment bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT coalesce(t.id_client, s.id_client) FROM payments p
    LEFT JOIN token_purchases t ON t.id_token_purchase = p.id_token_purchase
    LEFT JOIN subscriptions s ON s.id_subscription = p.id_subscription
    WHERE p.id_payment = p_id_payment;
$$;

CREATE FUNCTION check_single_tokens(p_id_single bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_single single_reservations%ROWTYPE;
    v_spent integer;
BEGIN
    SELECT * INTO v_single FROM single_reservations WHERE id_single_reservation = p_id_single;
    IF NOT FOUND THEN
        RETURN;
    END IF;
    SELECT -coalesce(sum(token_change), 0) INTO v_spent FROM token_balance_entries
    WHERE id_single_reservation = p_id_single;
    IF v_single.status IN ('confirmed', 'completed') AND v_spent <> v_single.bought_part THEN
        PERFORM raise_rule('single_tokens_paid', format('single %s has spent %s of its %s bought tokens',
            p_id_single, v_spent, v_single.bought_part));
    ELSIF v_single.status IN ('unpaid', 'cancelled', 'expired') AND v_spent <> 0
          AND v_single.cancel_reason IS DISTINCT FROM 'client blocked' THEN
        PERFORM raise_rule('single_tokens_paid', format('single %s keeps %s tokens it should have returned',
            p_id_single, v_spent));
    END IF;
END $$;

CREATE FUNCTION setting(p_code text) RETURNS interval
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_value interval;
BEGIN
    SELECT value INTO v_value FROM settings WHERE code = p_code;
    IF NOT FOUND THEN
        PERFORM raise_rule('setting_exists', format('there is no setting %s', p_code));
    END IF;
    RETURN v_value;
END $$;

CREATE FUNCTION token_hash(p_token text) RETURNS text
LANGUAGE sql IMMUTABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT encode(sha256(convert_to(p_token, 'UTF8')), 'hex');
$$;

CREATE FUNCTION new_token() RETURNS text
LANGUAGE sql VOLATILE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT encode(gen_random_bytes(32), 'hex');
$$;

CREATE FUNCTION start_user_session(p_token text, p_allow_unverified boolean DEFAULT false) RETURNS bigint
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_session user_sessions%ROWTYPE;
    v_status account_status;
BEGIN
    SELECT * INTO v_session FROM user_sessions
    WHERE token_hash = token_hash(p_token) AND revoked_at IS NULL AND expires_at > now()
    FOR UPDATE;
    IF NOT FOUND THEN
        PERFORM raise_rule('valid_session', 'the session is unknown, ended or expired');
    END IF;
    SELECT status INTO v_status FROM user_accounts WHERE id_user_account = v_session.id_user_account;
    IF v_status = 'blocked' OR (v_status = 'unverified' AND NOT p_allow_unverified) THEN
        PERFORM raise_rule('account_may_act', format('an account that is %s can''t do this', v_status));
    END IF;
    UPDATE user_sessions SET expires_at = now() + setting('user_session_lifetime')
    WHERE id_user_session = v_session.id_user_session;
    PERFORM set_config('app.id_staff_member', '', true);
    PERFORM set_config('app.id_user_account', v_session.id_user_account::text, true);
    RETURN v_session.id_user_account;
END $$;

CREATE FUNCTION start_staff_session(p_token text) RETURNS bigint
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_session staff_sessions%ROWTYPE;
BEGIN
    SELECT * INTO v_session FROM staff_sessions
    WHERE token_hash = token_hash(p_token) AND revoked_at IS NULL AND expires_at > now()
    FOR UPDATE;
    IF NOT FOUND THEN
        PERFORM raise_rule('valid_session', 'the session is unknown, ended or expired');
    END IF;
    IF NOT staff_employed(v_session.id_staff_member, current_date) THEN
        PERFORM raise_rule('account_may_act', 'the staff member isn''t employed now');
    END IF;
    UPDATE staff_sessions SET expires_at = now() + setting('staff_session_lifetime')
    WHERE id_staff_session = v_session.id_staff_session;
    PERFORM set_config('app.id_user_account', '', true);
    PERFORM set_config('app.id_staff_member', v_session.id_staff_member::text, true);
    RETURN v_session.id_staff_member;
END $$;

CREATE FUNCTION current_user_account() RETURNS bigint
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_id bigint := nullif(current_setting('app.id_user_account', true), '')::bigint;
BEGIN
    IF v_id IS NULL THEN
        PERFORM raise_rule('valid_session', 'no user session was started in this transaction');
    END IF;
    RETURN v_id;
END $$;

CREATE FUNCTION current_staff_member() RETURNS bigint
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_id bigint := nullif(current_setting('app.id_staff_member', true), '')::bigint;
BEGIN
    IF v_id IS NULL THEN
        PERFORM raise_rule('valid_session', 'no staff session was started in this transaction');
    END IF;
    RETURN v_id;
END $$;

CREATE FUNCTION staff_employed(p_id_staff_member bigint, p_on date) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT EXISTS (SELECT 1 FROM staff_members WHERE id_staff_member = p_id_staff_member
                   AND employed_from <= p_on AND (employed_until IS NULL OR employed_until >= p_on));
$$;

CREATE FUNCTION company_has_permission(p_id_user_account bigint, p_id_company bigint, p_code text)
RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT EXISTS (
        SELECT 1 FROM memberships m
        JOIN user_accounts u ON u.id_user_account = m.id_user_account
        JOIN companies c ON c.id_company = m.id_company
        WHERE m.id_user_account = p_id_user_account AND m.id_company = p_id_company
          AND u.status = 'active' AND c.status = 'active'
          AND membership_current(m.id_membership, current_date)
          AND company_role_has_permission(membership_role_at(m.id_membership, now()), p_code));
$$;

CREATE FUNCTION staff_role_has_permission(p_id_staff_role bigint, p_code text) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    WITH RECURSIVE held AS (
        SELECT id_staff_role, id_inherits_from_staff_role FROM staff_roles
        WHERE id_staff_role = p_id_staff_role
        UNION
        SELECT r.id_staff_role, r.id_inherits_from_staff_role FROM staff_roles r
        JOIN held h ON r.id_staff_role = h.id_inherits_from_staff_role
    )
    SELECT EXISTS (SELECT 1 FROM held h
                   JOIN staff_role_permissions rp ON rp.id_staff_role = h.id_staff_role
                   JOIN staff_permissions p ON p.id_staff_permission = rp.id_staff_permission
                   WHERE p.code = p_code);
$$;

CREATE FUNCTION staff_has_permission(p_id_staff_member bigint, p_code text, p_id_building bigint DEFAULT NULL)
RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    WITH current_roles AS (
        SELECT a.id_staff_role, a.id_building FROM staff_role_assignments a
        WHERE a.id_staff_member = p_id_staff_member
          AND a.starts_at <= now() AND (a.ends_at IS NULL OR a.ends_at > now())
          AND staff_employed(p_id_staff_member, current_date)
    )
    SELECT CASE
        WHEN (SELECT is_building_level FROM staff_permissions WHERE code = p_code) THEN
            EXISTS (SELECT 1 FROM current_roles c
                    WHERE c.id_building = p_id_building AND staff_role_has_permission(c.id_staff_role,
                        p_code))
            OR EXISTS (SELECT 1 FROM current_roles c
                       WHERE staff_role_has_permission(c.id_staff_role, p_code || '_any'))
        ELSE
            EXISTS (SELECT 1 FROM current_roles c WHERE staff_role_has_permission(c.id_staff_role, p_code))
        END;
$$;

CREATE FUNCTION token_price(p_id_currency character(3), p_on date) RETURNS numeric
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT price FROM token_prices WHERE id_currency = p_id_currency AND valid_from <= p_on
    ORDER BY valid_from DESC LIMIT 1;
$$;

CREATE FUNCTION tier_price(p_id_tier bigint, p_id_currency character(3), p_on date) RETURNS numeric
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT price FROM tier_prices WHERE id_tier = p_id_tier AND id_currency = p_id_currency
        AND valid_from <= p_on
    ORDER BY valid_from DESC LIMIT 1;
$$;

CREATE FUNCTION tier_allowance(p_id_tier bigint, p_on date) RETURNS integer
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT coalesce((SELECT tokens FROM tier_allowances WHERE id_tier = p_id_tier AND valid_from <= p_on
                     ORDER BY valid_from DESC LIMIT 1), 0);
$$;

CREATE FUNCTION token_cost(p_id_space bigint, p_starts_at timestamptz, p_ends_at timestamptz,
                           p_on date DEFAULT current_date) RETURNS integer
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT space_token_cost(p_id_space, p_on) * (extract(epoch FROM p_ends_at - p_starts_at)::integer / 60);
$$;

CREATE FUNCTION allowance_available(p_id_client bigint, p_at timestamptz) RETURNS integer
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT coalesce((SELECT allowance_left FROM subscription_periods
                     WHERE id_subscription_period = period_at(p_id_client, p_at)), 0);
$$;

CREATE FUNCTION split_cost(p_id_client bigint, p_at timestamptz, p_cost integer,
                           OUT allowance_part integer, OUT bought_part integer, OUT tokens_to_buy integer)
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    allowance_part := least(p_cost, allowance_available(p_id_client, p_at));
    bought_part := p_cost - allowance_part;
    tokens_to_buy := greatest(0, bought_part - (SELECT token_balance FROM clients
        WHERE id_client = p_id_client));
END $$;

CREATE FUNCTION space_is_free(p_id_space bigint, p_starts_at timestamptz,
    p_ends_at timestamptz) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT (booking_problem(p_id_space, p_starts_at, p_ends_at, NULL, NULL)).rule IS NULL;
$$;

CREATE FUNCTION free_spaces(p_id_building bigint, p_starts_at timestamptz, p_ends_at timestamptz)
RETURNS SETOF bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT s.id_space FROM spaces s JOIN rooms r ON r.id_room = s.id_room
        JOIN floors f ON f.id_floor = r.id_floor
    WHERE f.id_building = p_id_building AND space_is_free(s.id_space, p_starts_at, p_ends_at)
    ORDER BY s.id_space;
$$;

CREATE FUNCTION user_may_be_in(p_id_user_account bigint, p_id_space bigint, p_at timestamptz) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT EXISTS (
        SELECT 1 FROM single_reservations s JOIN reservations r ON r.id_reservation = s.id_reservation
        LEFT JOIN user_accounts u ON u.id_client = r.id_client
        LEFT JOIN memberships m ON m.id_membership = r.id_made_by_membership
        LEFT JOIN reservation_requests rr ON rr.id_reservation_request = r.id_reservation_request
        LEFT JOIN requests q ON q.id_request = rr.id_request
        WHERE s.id_space = p_id_space AND s.status = 'confirmed'
          AND s.starts_at <= p_at AND p_at < s.ends_at
          AND (p_id_user_account = u.id_user_account
               OR (p_id_user_account IN (m.id_user_account, q.id_asker_user_account)
                   AND EXISTS (SELECT 1 FROM memberships cm JOIN companies c ON c.id_company = cm.id_company
                               WHERE c.id_client = r.id_client AND cm.id_user_account = p_id_user_account
                                 AND membership_current(cm.id_membership, p_at::date)))))
    OR EXISTS (
        SELECT 1 FROM access_grants g
        WHERE reservation_space(g.id_reservation) = p_id_space AND g.revoked_at IS NULL
          AND g.starts_at <= p_at AND p_at < g.ends_at
          AND (g.id_receiver_user_account = p_id_user_account
               OR EXISTS (SELECT 1 FROM group_memberships gm
                          WHERE gm.id_user_group = g.id_user_group AND gm.id_user_account = p_id_user_account
                            AND gm.starts_on <= p_at::date
                                AND (gm.ends_on IS NULL OR gm.ends_on > p_at::date)))
          AND EXISTS (SELECT 1 FROM single_reservations s
                      WHERE s.id_space = p_id_space AND s.status = 'confirmed'
                        AND s.starts_at <= p_at AND p_at < s.ends_at
                        AND (s.id_reservation = g.id_reservation
                             OR s.id_periodic_reservation = (SELECT id_periodic_reservation
                                 FROM periodic_reservations
                                                             WHERE id_reservation = g.id_reservation))));
$$;

CREATE FUNCTION people_inside(p_id_space bigint) RETURNS integer
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT count(*)::integer FROM (
        SELECT DISTINCT ON (t.id_user_account) t.id_user_account, e.direction
        FROM entry_logs e JOIN access_tokens t ON t.id_access_token = e.id_access_token
        WHERE e.id_space = p_id_space AND t.id_user_account IS NOT NULL
          AND (e.occurred_at AT TIME ZONE space_time_zone(p_id_space))::date
              = (now() AT TIME ZONE space_time_zone(p_id_space))::date
        ORDER BY t.id_user_account, e.occurred_at DESC, e.id_entry_log DESC) last_entry
    WHERE last_entry.direction = 'in' AND user_may_be_in(last_entry.id_user_account, p_id_space, now());
$$;

CREATE FUNCTION entry_problem(p_token text, p_id_space bigint, p_direction entry_direction DEFAULT 'in')
RETURNS text
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_token access_tokens%ROWTYPE;
BEGIN
    SELECT * INTO v_token FROM access_tokens WHERE token_hash = token_hash(p_token);
    IF NOT FOUND OR v_token.revoked_at IS NOT NULL OR v_token.expires_at <= now() THEN
        RETURN 'valid_access_token';
    END IF;
    IF p_direction = 'out' THEN
        RETURN NULL;
    END IF;
    IF v_token.id_staff_member IS NOT NULL THEN
        IF NOT staff_has_permission(v_token.id_staff_member, 'space.enter', space_building(p_id_space)) THEN
            RETURN 'staff_may_enter';
        END IF;
        RETURN NULL;
    END IF;
    IF NOT user_may_be_in(v_token.id_user_account, p_id_space, now()) THEN
        RETURN 'user_may_enter';
    END IF;
    IF people_inside(p_id_space) >= (SELECT capacity FROM spaces WHERE id_space = p_id_space) THEN
        RETURN 'space_capacity';
    END IF;
    RETURN NULL;
END $$;

CREATE FUNCTION new_code() RETURNS text
LANGUAGE sql VOLATILE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT lpad(((('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');
$$;

CREATE FUNCTION user_client(p_id_user_account bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT id_client FROM user_accounts WHERE id_user_account = p_id_user_account;
$$;

CREATE FUNCTION current_membership(p_id_user_account bigint, p_id_company bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT id_membership FROM memberships
    WHERE id_user_account = p_id_user_account AND id_company = p_id_company
      AND membership_current(id_membership, current_date);
$$;

CREATE FUNCTION require_company_permission(p_id_user_account bigint, p_id_company bigint, p_code text)
RETURNS void
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NOT company_has_permission(p_id_user_account, p_id_company, p_code) THEN
        PERFORM raise_rule('company_permission',
            format('user %s may not use %s for company %s', p_id_user_account, p_code, p_id_company));
    END IF;
END $$;

CREATE FUNCTION require_staff_permission(p_id_staff_member bigint, p_code text,
    p_id_building bigint DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NOT staff_has_permission(p_id_staff_member, p_code, p_id_building) THEN
        PERFORM raise_rule('staff_permission', format('staff member %s may not use %s%s',
            p_id_staff_member, p_code,
            CASE WHEN p_id_building IS NULL THEN '' ELSE format(' in building %s', p_id_building) END));
    END IF;
END $$;

CREATE FUNCTION acting_client(p_id_user_account bigint, p_id_company bigint, p_code text) RETURNS bigint
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF p_id_company IS NULL THEN
        RETURN user_client(p_id_user_account);
    END IF;
    PERFORM require_company_permission(p_id_user_account, p_id_company, p_code);
    RETURN (SELECT id_client FROM companies WHERE id_company = p_id_company);
END $$;

CREATE FUNCTION may_act_for_client(p_id_user_account bigint, p_id_client bigint, p_code text) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT user_client(p_id_user_account) = p_id_client
        OR company_has_permission(p_id_user_account, client_company(p_id_client), p_code);
$$;

CREATE FUNCTION lock_client(p_id_client bigint) RETURNS void
LANGUAGE sql SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT 1 FROM clients WHERE id_client = p_id_client FOR UPDATE;
$$;

CREATE FUNCTION lock_spaces(p_spaces bigint[]) RETURNS void
LANGUAGE sql SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT 1 FROM spaces WHERE id_space = ANY (p_spaces) ORDER BY id_space FOR UPDATE;
$$;

CREATE FUNCTION lock_client_periods(p_id_client bigint) RETURNS void
LANGUAGE sql SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT 1 FROM subscription_periods p JOIN subscriptions s ON s.id_subscription = p.id_subscription
    WHERE s.id_client = p_id_client AND p.starts_at + s.period_length > now()
    ORDER BY p.id_subscription_period FOR UPDATE OF p;
$$;

CREATE FUNCTION client_spaces(p_id_client bigint) RETURNS bigint[]
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT coalesce(array_agg(DISTINCT x.id_space), '{}') FROM (
        SELECT s.id_space FROM single_reservations s
            JOIN reservations r ON r.id_reservation = s.id_reservation
        WHERE r.id_client = p_id_client AND s.status IN ('confirmed', 'unpaid') AND s.ends_at > now()
        UNION
        SELECT p.id_space FROM periodic_reservations p
            JOIN reservations r ON r.id_reservation = p.id_reservation
        WHERE r.id_client = p_id_client AND p.status <> 'ended') x;
$$;

CREATE FUNCTION lock_client_scope(p_id_client bigint, p_spaces bigint[]) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM lock_spaces(p_spaces);
    PERFORM lock_client_periods(p_id_client);
    PERFORM lock_client(p_id_client);
END $$;

CREATE FUNCTION create_repeats(p_id_periodic bigint, p_until timestamptz) RETURNS integer
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_p periodic_reservations%ROWTYPE;
    v_res reservations%ROWTYPE;
    v_tz text;
    v_day date;
    v_start timestamptz;
    v_end timestamptz;
    v_cost integer;
    v_split record;
    v_id_reservation bigint;
    v_id_single bigint;
    v_count integer := 0;
BEGIN
    SELECT * INTO v_p FROM periodic_reservations WHERE id_periodic_reservation = p_id_periodic;
    IF NOT FOUND OR v_p.status = 'ended' THEN
        RETURN 0;
    END IF;
    SELECT * INTO v_res FROM reservations WHERE id_reservation = v_p.id_reservation;
    PERFORM lock_client_scope(v_res.id_client, ARRAY[v_p.id_space]);
    SELECT * INTO v_p FROM periodic_reservations WHERE id_periodic_reservation = p_id_periodic FOR UPDATE;
    IF v_p.status = 'ended' THEN
        RETURN 0;
    END IF;
    v_tz := space_time_zone(v_p.id_space);
    FOR v_day IN
        SELECT d::date FROM generate_series(greatest(v_p.starts_on, (now() AT TIME ZONE v_tz)::date),
            least(coalesce(v_p.ends_on, (p_until AT TIME ZONE v_tz)::date),
                (p_until AT TIME ZONE v_tz)::date),
            interval '1 day') d
        WHERE extract(isodow FROM d) = v_p.weekday
    LOOP
        v_start := (v_day + v_p.start_time) AT TIME ZONE v_tz;
        v_end := (v_day + v_p.end_time) AT TIME ZONE v_tz;
        CONTINUE WHEN v_start <= now() OR v_start >= p_until;
        CONTINUE WHEN EXISTS (SELECT 1 FROM single_reservations
                              WHERE id_periodic_reservation = p_id_periodic AND starts_at = v_start);
        CONTINUE WHEN (booking_problem(v_p.id_space, v_start, v_end, NULL, p_id_periodic)).rule IS NOT NULL;
        v_cost := token_cost(v_p.id_space, v_start, v_end);
        CONTINUE WHEN v_cost IS NULL;
        SELECT * INTO v_split FROM split_cost(v_res.id_client, v_start, v_cost);
        INSERT INTO reservations (id_client, id_made_by_membership)
        VALUES (v_res.id_client, v_res.id_made_by_membership) RETURNING id_reservation INTO v_id_reservation;
        IF v_split.tokens_to_buy = 0 THEN
            INSERT INTO single_reservations (id_reservation, id_space, id_periodic_reservation,
                starts_at, ends_at,
                                             token_cost, allowance_part, bought_part)
            VALUES (v_id_reservation, v_p.id_space, p_id_periodic, v_start, v_end,
                    v_cost, v_split.allowance_part, v_split.bought_part)
            RETURNING id_single_reservation INTO v_id_single;
            IF v_split.bought_part > 0 THEN
                INSERT INTO token_balance_entries (id_single_reservation, token_change)
                VALUES (v_id_single, -v_split.bought_part);
            END IF;
        ELSE
            INSERT INTO single_reservations (id_reservation, id_space, id_periodic_reservation,
                starts_at, ends_at,
                                             token_cost, allowance_part, bought_part, status)
            VALUES (v_id_reservation, v_p.id_space, p_id_periodic, v_start, v_end, v_cost, 0, v_cost,
                'unpaid');
            UPDATE periodic_reservations SET status = 'payment_overdue'
            WHERE id_periodic_reservation = p_id_periodic AND status = 'active';
        END IF;
        v_count := v_count + 1;
    END LOOP;
    RETURN v_count;
END $$;

CREATE FUNCTION repeats_until(p_id_periodic bigint) RETURNS timestamptz
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT now() + setting('repeat_lead_time') WHERE p_id_periodic IS NOT NULL;
$$;

CREATE FUNCTION company_role(p_name text) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT id_company_role FROM company_roles WHERE name = p_name;
$$;

CREATE FUNCTION use_code(p_email text, p_purpose one_time_code_purpose, p_code text) RETURNS bigint
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_code one_time_codes%ROWTYPE;
BEGIN
    SELECT c.* INTO v_code FROM one_time_codes c
    JOIN user_accounts u ON u.id_user_account = c.id_user_account
    WHERE lower(btrim(u.email)) = lower(btrim(p_email)) AND c.purpose = p_purpose
    ORDER BY c.sent_at DESC, c.id_one_time_code DESC LIMIT 1
    FOR UPDATE OF c;
    IF NOT FOUND OR v_code.used_at IS NOT NULL OR v_code.expires_at <= now()
        OR v_code.failed_attempts >= 5 THEN
        RETURN NULL;
    END IF;
    IF crypt(p_code, v_code.code_hash) <> v_code.code_hash THEN
        UPDATE one_time_codes SET failed_attempts = failed_attempts + 1
        WHERE id_one_time_code = v_code.id_one_time_code;
        RETURN NULL;
    END IF;
    UPDATE one_time_codes SET used_at = now() WHERE id_one_time_code = v_code.id_one_time_code;
    RETURN v_code.id_user_account;
END $$;

CREATE FUNCTION cancel_broken_singles(p_id_staff_member bigint, p_spaces bigint[], p_rule text, p_reason text)
RETURNS integer
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_count integer;
BEGIN
    PERFORM 1 FROM spaces WHERE id_space = ANY (p_spaces) ORDER BY id_space FOR UPDATE;
    UPDATE single_reservations s SET status = 'cancelled', cancelled_at = now(), cancel_reason = p_reason,
           id_cancelled_by_staff_member = p_id_staff_member
    WHERE s.id_space = ANY (p_spaces) AND s.status IN ('confirmed', 'unpaid') AND s.starts_at > now()
      AND (booking_problem(s.id_space, s.starts_at, s.ends_at, s.id_single_reservation,
                           s.id_periodic_reservation)).rule = p_rule;
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END $$;

CREATE FUNCTION end_retired_periodics(p_spaces bigint[]) RETURNS integer
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_count integer;
BEGIN
    UPDATE periodic_reservations p SET status = 'ended',
           ends_on = greatest(p.starts_on, space_retired_on(p.id_space) - 1)
    WHERE p.id_space = ANY (p_spaces) AND p.status <> 'ended'
      AND space_retired_on(p.id_space) IS NOT NULL
      AND (p.ends_on IS NULL OR p.ends_on >= space_retired_on(p.id_space));
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END $$;

CREATE FUNCTION building_spaces(p_id_building bigint) RETURNS bigint[]
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT coalesce(array_agg(s.id_space ORDER BY s.id_space), '{}') FROM spaces s
    JOIN rooms r ON r.id_room = s.id_room JOIN floors f ON f.id_floor = r.id_floor
    WHERE f.id_building = p_id_building;
$$;

CREATE FUNCTION schema_version() RETURNS integer
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT max(version) FROM schema_versions
$$;

CREATE FUNCTION building_today(p_id_building bigint) RETURNS date
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT (now() AT TIME ZONE time_zone)::date FROM buildings WHERE id_building = p_id_building;
$$;

COMMIT;
