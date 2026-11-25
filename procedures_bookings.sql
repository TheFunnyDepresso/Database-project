BEGIN TRANSACTION;

-- Books one single for a client after taking the locks and checking every rule, paying from allowance first
-- and then bought tokens. The shared core of every booking.
CREATE FUNCTION make_single_booking(p_id_client bigint, p_id_membership bigint,
    p_id_reservation_request bigint,
                                    p_id_space bigint, p_starts_at timestamptz, p_ends_at timestamptz)
RETURNS bigint
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_cost integer;
    v_split record;
    v_problem record;
    v_id_reservation bigint;
    v_id_single bigint;
BEGIN
    PERFORM lock_client_scope(p_id_client, ARRAY[p_id_space]);
    SELECT * INTO v_problem FROM booking_problem(p_id_space, p_starts_at, p_ends_at, NULL, NULL);
    IF v_problem.rule IS NOT NULL THEN
        PERFORM raise_rule(v_problem.rule, v_problem.detail);
    END IF;
    v_cost := token_cost(p_id_space, p_starts_at, p_ends_at);
    IF v_cost IS NULL THEN
        PERFORM raise_rule('single_cost', format('space %s has no token cost', p_id_space));
    END IF;
    SELECT * INTO v_split FROM split_cost(p_id_client, p_starts_at, v_cost);
    IF v_split.tokens_to_buy > 0 THEN
        PERFORM raise_rule('enough_tokens', format('buy %s more tokens first', v_split.tokens_to_buy));
    END IF;
    INSERT INTO reservations (id_client, id_reservation_request, id_made_by_membership)
    VALUES (p_id_client, p_id_reservation_request,
        p_id_membership) RETURNING id_reservation INTO v_id_reservation;
    INSERT INTO single_reservations (id_reservation, id_space, starts_at, ends_at, token_cost, allowance_part,
                                     bought_part)
    VALUES (v_id_reservation, p_id_space, p_starts_at, p_ends_at, v_cost, v_split.allowance_part,
        v_split.bought_part)
    RETURNING id_single_reservation INTO v_id_single;
    IF v_split.bought_part > 0 THEN
        INSERT INTO token_balance_entries (id_single_reservation, token_change) VALUES (v_id_single,
            -v_split.bought_part);
    END IF;
    RETURN v_id_single;
END $$;

-- Books a space for a user or, with the right permission, for their company.
CREATE PROCEDURE book_single(p_token text, p_id_company bigint, p_id_space bigint, p_starts_at timestamptz,
                             p_ends_at timestamptz, INOUT p_id_single_reservation bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_client bigint := acting_client(v_user, p_id_company, 'reservation.book_direct');
BEGIN
    p_id_single_reservation := make_single_booking(v_client,
        CASE WHEN p_id_company IS NOT NULL THEN current_membership(v_user, p_id_company) END, NULL,
        p_id_space, p_starts_at, p_ends_at);
END $$;

-- Finds a single the user may change or cancel, locks what it needs and, when asked, checks the change
-- deadline.
CREATE FUNCTION single_for_client_action(p_id_user_account bigint, p_id_single bigint, p_deadline boolean)
RETURNS single_reservations
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_single single_reservations%ROWTYPE;
    v_client bigint;
BEGIN
    SELECT * INTO v_single FROM single_reservations WHERE id_single_reservation = p_id_single;
    v_client := (SELECT id_client FROM reservations WHERE id_reservation = v_single.id_reservation);
    IF NOT FOUND OR NOT may_act_for_client(p_id_user_account, v_client, 'reservation.book_direct') THEN
        PERFORM raise_rule('own_reservation', format('user %s may not change single %s',
            p_id_user_account, p_id_single));
    END IF;
    PERFORM lock_client_scope(v_client, ARRAY[v_single.id_space]);
    SELECT * INTO v_single FROM single_reservations WHERE id_single_reservation = p_id_single FOR UPDATE;
    IF p_deadline AND v_single.starts_at - setting('booking_change_deadline') < now() THEN
        PERFORM raise_rule('change_deadline',
            format('single %s can be changed or cancelled until %s before it starts',
            p_id_single, setting('booking_change_deadline')));
    END IF;
    RETURN v_single;
END $$;

-- Moves a confirmed single to another time until shortly before it starts, working out the cost again.
CREATE PROCEDURE change_single(p_token text, p_id_single_reservation bigint, p_starts_at timestamptz,
                               p_ends_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_old single_reservations%ROWTYPE := single_for_client_action(v_user, p_id_single_reservation, true);
    v_client bigint := (SELECT id_client FROM reservations WHERE id_reservation = v_old.id_reservation);
    v_cost integer;
    v_allowance integer;
    v_bought integer;
    v_problem record;
BEGIN
    IF v_old.status <> 'confirmed' OR v_old.id_periodic_reservation IS NOT NULL THEN
        PERFORM raise_rule('single_changeable',
            'only a confirmed single that is not a repeat can be changed');
    END IF;
    SELECT * INTO v_problem FROM booking_problem(v_old.id_space, p_starts_at, p_ends_at,
        p_id_single_reservation, NULL);
    IF v_problem.rule IS NOT NULL THEN
        PERFORM raise_rule(v_problem.rule, v_problem.detail);
    END IF;
    v_cost := token_cost(v_old.id_space, p_starts_at, p_ends_at);
    v_allowance := least(v_cost, allowance_available(v_client, p_starts_at)
        + CASE WHEN period_at(v_client, v_old.starts_at) = period_at(v_client, p_starts_at)
               THEN v_old.allowance_part ELSE 0 END);
    v_bought := v_cost - v_allowance;
    IF v_bought > (SELECT token_balance FROM clients WHERE id_client = v_client) + v_old.bought_part THEN
        PERFORM raise_rule('enough_tokens', format('buy %s more tokens first',
            v_bought - v_old.bought_part - (SELECT token_balance FROM clients WHERE id_client = v_client)));
    END IF;
    UPDATE single_reservations SET starts_at = p_starts_at, ends_at = p_ends_at, token_cost = v_cost,
           allowance_part = v_allowance, bought_part = v_bought
    WHERE id_single_reservation = p_id_single_reservation;
    IF v_bought <> v_old.bought_part THEN
        INSERT INTO token_balance_entries (id_single_reservation, token_change)
        VALUES (p_id_single_reservation, v_old.bought_part - v_bought);
    END IF;
END $$;

-- Cancels a single until shortly before it starts and gives the tokens and allowance back.
CREATE PROCEDURE cancel_single(p_token text, p_id_single_reservation bigint, p_reason text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_single single_reservations%ROWTYPE := single_for_client_action(v_user, p_id_single_reservation, true);
BEGIN
    IF v_single.status NOT IN ('confirmed', 'unpaid') THEN
        PERFORM raise_rule('single_open', format('single %s is already %s', p_id_single_reservation,
            v_single.status));
    END IF;
    UPDATE single_reservations SET status = 'cancelled', cancelled_at = now(), cancel_reason = p_reason,
           id_cancelled_by_user_account = v_user
    WHERE id_single_reservation = p_id_single_reservation;
END $$;

-- Lets staff cancel a single at any time, with everything given back.
CREATE PROCEDURE staff_cancel_single(p_token text, p_id_single_reservation bigint, p_reason text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
    v_single single_reservations%ROWTYPE;
BEGIN
    SELECT * INTO v_single FROM single_reservations WHERE id_single_reservation = p_id_single_reservation;
    PERFORM require_staff_permission(v_staff, 'reservation.cancel', space_building(v_single.id_space));
    PERFORM lock_client_scope((SELECT id_client FROM reservations
        WHERE id_reservation = v_single.id_reservation),
                              ARRAY[v_single.id_space]);
    SELECT * INTO v_single FROM single_reservations
        WHERE id_single_reservation = p_id_single_reservation FOR UPDATE;
    IF v_single.status NOT IN ('confirmed', 'unpaid') THEN
        PERFORM raise_rule('single_open', format('single %s is already %s', p_id_single_reservation,
            v_single.status));
    END IF;
    UPDATE single_reservations SET status = 'cancelled', cancelled_at = now(), cancel_reason = p_reason,
           id_cancelled_by_staff_member = v_staff
    WHERE id_single_reservation = p_id_single_reservation;
END $$;

-- Creates a weekly booking and books and pays every repeat inside the lead time at once; refused when they
-- can't all be paid.
CREATE PROCEDURE create_periodic(p_token text, p_id_company bigint, p_id_space bigint, p_weekday integer,
                                 p_start_time time, p_end_time time, p_starts_on date, p_ends_on date,
                                 INOUT p_id_periodic_reservation bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_client bigint := acting_client(v_user, p_id_company, 'reservation.book_direct');
    v_id_reservation bigint;
    v_short integer;
BEGIN
    IF p_starts_on < current_date THEN
        PERFORM raise_rule('booking_in_future', 'a periodic reservation starts today or later');
    END IF;
    INSERT INTO reservations (id_client, id_made_by_membership)
    VALUES (v_client, CASE WHEN p_id_company IS NOT NULL THEN current_membership(v_user, p_id_company) END)
    RETURNING id_reservation INTO v_id_reservation;
    INSERT INTO periodic_reservations (id_reservation, id_space, weekday, start_time, end_time,
        starts_on, ends_on)
    VALUES (v_id_reservation, p_id_space, p_weekday, p_start_time, p_end_time, p_starts_on, p_ends_on)
    RETURNING id_periodic_reservation INTO p_id_periodic_reservation;
    PERFORM create_repeats(p_id_periodic_reservation, repeats_until(p_id_periodic_reservation));
    v_short := (SELECT sum(s.token_cost) FROM single_reservations s
                WHERE s.id_periodic_reservation = p_id_periodic_reservation AND s.status = 'unpaid')
               - (SELECT token_balance FROM clients WHERE id_client = v_client)
               - coalesce((SELECT sum(x.allowance_left) FROM (
                     SELECT DISTINCT p.id_subscription_period, p.allowance_left
                     FROM single_reservations s JOIN subscription_periods p
                       ON p.id_subscription_period = period_at(v_client, s.starts_at)
                     WHERE s.id_periodic_reservation = p_id_periodic_reservation
                         AND s.status = 'unpaid') x), 0);
    IF EXISTS (SELECT 1 FROM single_reservations
               WHERE id_periodic_reservation = p_id_periodic_reservation AND status = 'unpaid') THEN
        PERFORM raise_rule('enough_tokens',
            format('buy %s more tokens first to pay the repeats of the next %s',
            greatest(v_short, 1), setting('repeat_lead_time')));
    END IF;
END $$;

-- Ends a weekly booking now, or from a later date; repeats after the end are cancelled with a full return.
CREATE PROCEDURE end_periodic(p_token text, p_id_periodic_reservation bigint, p_ends_on date DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_p periodic_reservations%ROWTYPE;
    v_client bigint;
    v_end date;
BEGIN
    SELECT * INTO v_p FROM periodic_reservations WHERE id_periodic_reservation = p_id_periodic_reservation;
    v_client := (SELECT id_client FROM reservations WHERE id_reservation = v_p.id_reservation);
    IF NOT FOUND OR NOT may_act_for_client(v_user, v_client, 'reservation.book_direct') THEN
        PERFORM raise_rule('own_reservation', 'the periodic reservation is not one this user can end');
    END IF;
    PERFORM lock_client_scope(v_client, ARRAY[v_p.id_space]);
    SELECT * INTO v_p FROM periodic_reservations
        WHERE id_periodic_reservation = p_id_periodic_reservation FOR UPDATE;
    IF v_p.status = 'ended' THEN
        PERFORM raise_rule('periodic_open', 'the periodic reservation has already ended');
    END IF;
    v_end := greatest(coalesce(p_ends_on, current_date), v_p.starts_on, current_date);
    IF v_end > v_p.ends_on THEN
        PERFORM raise_rule('periodic_end_earlier', format('the periodic reservation already ends on %s',
            v_p.ends_on));
    END IF;
    IF v_end <= current_date THEN
        UPDATE periodic_reservations SET status = 'ended', ends_on = v_end
        WHERE id_periodic_reservation = p_id_periodic_reservation;
    ELSE
        UPDATE periodic_reservations SET ends_on = v_end
            WHERE id_periodic_reservation = p_id_periodic_reservation;
    END IF;
    UPDATE single_reservations SET status = 'cancelled', cancelled_at = now(),
           cancel_reason = 'periodic reservation ended', id_cancelled_by_user_account = v_user
    WHERE id_periodic_reservation = p_id_periodic_reservation AND status IN ('confirmed', 'unpaid')
      AND (starts_at AT TIME ZONE space_time_zone(id_space))::date > v_end;
END $$;

-- Pays an unpaid repeat that hasn't started yet; the weekly booking is back to active once nothing is
-- unpaid.
CREATE PROCEDURE pay_overdue_repeat(p_token text, p_id_single_reservation bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_single single_reservations%ROWTYPE := single_for_client_action(v_user, p_id_single_reservation, false);
    v_client bigint := (SELECT id_client FROM reservations WHERE id_reservation = v_single.id_reservation);
    v_split record;
BEGIN
    IF v_single.status <> 'unpaid' THEN
        PERFORM raise_rule('unpaid_repeat', format('single %s isn''t an unpaid repeat',
            p_id_single_reservation));
    END IF;
    IF v_single.starts_at <= now() THEN
        PERFORM raise_rule('booking_in_future', format('single %s has already started',
            p_id_single_reservation));
    END IF;
    SELECT * INTO v_split FROM split_cost(v_client, v_single.starts_at, v_single.token_cost);
    IF v_split.tokens_to_buy > 0 THEN
        PERFORM raise_rule('enough_tokens', format('buy %s more tokens first', v_split.tokens_to_buy));
    END IF;
    UPDATE single_reservations SET status = 'confirmed', allowance_part = v_split.allowance_part,
           bought_part = v_split.bought_part
    WHERE id_single_reservation = p_id_single_reservation;
    IF v_split.bought_part > 0 THEN
        INSERT INTO token_balance_entries (id_single_reservation, token_change)
        VALUES (p_id_single_reservation, -v_split.bought_part);
    END IF;
END $$;

-- Grants or rejects a member's request. A granted reservation request books for the company; a granted
-- access request gives access to the company booking.
CREATE PROCEDURE decide_request(p_token text, p_id_request bigint, p_grant boolean,
    p_message text DEFAULT NULL,
                                INOUT p_id_created bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_req requests%ROWTYPE;
    v_rr reservation_requests%ROWTYPE;
    v_ar access_requests%ROWTYPE;
    v_id_reservation bigint;
BEGIN
    SELECT * INTO v_req FROM requests WHERE id_request = p_id_request FOR UPDATE;
    IF NOT FOUND OR v_req.status <> 'pending' THEN
        PERFORM raise_rule('request_pending', format('request %s isn''t pending', p_id_request));
    END IF;
    PERFORM require_company_permission(v_user, v_req.id_receiver_company, 'request.decide');
    SELECT * INTO v_rr FROM reservation_requests WHERE id_request = p_id_request;
    SELECT * INTO v_ar FROM access_requests WHERE id_request = p_id_request;
    IF p_grant AND v_ar.id_access_request IS NOT NULL THEN
        v_id_reservation := company_reservation_covering(v_req.id_receiver_company, v_ar.id_space,
                                                         v_ar.starts_at, v_ar.ends_at);
        IF v_id_reservation IS NULL THEN
            PERFORM raise_rule('company_holds_space',
                'the company has no booking of that space for that time');
        END IF;
    END IF;
    UPDATE requests SET status = CASE WHEN p_grant THEN 'granted'::request_status ELSE 'rejected' END,
           decided_at = now(), id_decider_user_account = v_user, response_message = p_message
    WHERE id_request = p_id_request;
    IF p_grant AND v_rr.id_reservation_request IS NOT NULL THEN
        p_id_created := make_single_booking((SELECT id_client FROM companies
                                             WHERE id_company = v_req.id_receiver_company),
                                            NULL, v_rr.id_reservation_request, v_rr.id_space,
                                            v_rr.starts_at, v_rr.ends_at);
    ELSIF p_grant THEN
        INSERT INTO access_grants (id_reservation, id_receiver_user_account, id_user_group, id_access_request,
                                   starts_at, ends_at)
        VALUES (v_id_reservation, v_ar.id_user_account, v_ar.id_user_group, v_ar.id_access_request,
                v_ar.starts_at, v_ar.ends_at)
        RETURNING id_access_grant INTO p_id_created;
    END IF;
END $$;

-- Checks that a user may give access to a reservation and returns the membership they act through, if it is
-- a company booking.
CREATE FUNCTION may_give_access(p_id_user_account bigint, p_id_reservation bigint) RETURNS bigint
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_client bigint := (SELECT id_client FROM reservations WHERE id_reservation = p_id_reservation);
    v_company bigint := client_company(v_client);
BEGIN
    IF v_company IS NULL THEN
        IF user_client(p_id_user_account) IS DISTINCT FROM v_client THEN
            PERFORM raise_rule('own_reservation', 'only the client gives access to their reservation');
        END IF;
        RETURN NULL;
    END IF;
    PERFORM require_company_permission(p_id_user_account, v_company, 'access.grant');
    RETURN current_membership(p_id_user_account, v_company);
END $$;

-- Lets a user, a guest or a company group into a reservation for a time inside it.
CREATE PROCEDURE grant_access(p_token text, p_id_reservation bigint, p_id_receiver_user_account bigint,
                              p_id_user_group bigint, p_starts_at timestamptz, p_ends_at timestamptz,
                              INOUT p_id_access_grant bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_giver bigint := may_give_access(v_user, p_id_reservation);
BEGIN
    IF NOT EXISTS (SELECT 1 FROM single_reservations WHERE id_reservation = p_id_reservation
                   AND status = 'confirmed' AND starts_at <= p_starts_at AND p_ends_at <= ends_at)
       AND NOT EXISTS (SELECT 1 FROM periodic_reservations p WHERE p.id_reservation = p_id_reservation
                       AND p.status <> 'ended'
                       AND (p_starts_at AT TIME ZONE space_time_zone(p.id_space))::date >= p.starts_on
                       AND (p.ends_on IS NULL
                           OR (p_ends_at AT TIME ZONE space_time_zone(p.id_space))::date <= p.ends_on))
    THEN
        PERFORM raise_rule('grant_within_reservation', 'a grant lies inside the time of its reservation');
    END IF;
    INSERT INTO access_grants (id_reservation, id_receiver_user_account, id_user_group,
        id_given_by_membership,
                               starts_at, ends_at)
    VALUES (p_id_reservation, p_id_receiver_user_account, p_id_user_group, v_giver, p_starts_at, p_ends_at)
    RETURNING id_access_grant INTO p_id_access_grant;
END $$;

-- Takes back an access grant from now on.
CREATE PROCEDURE revoke_access(p_token text, p_id_access_grant bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    PERFORM may_give_access(v_user, (SELECT id_reservation FROM access_grants
        WHERE id_access_grant = p_id_access_grant));
    UPDATE access_grants SET revoked_at = now()
    WHERE id_access_grant = p_id_access_grant AND revoked_at IS NULL;
END $$;

-- Gives a user a short-lived token to open doors.
CREATE PROCEDURE issue_access_token(p_token text, INOUT p_access_token text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    p_access_token := new_token();
    INSERT INTO access_tokens (id_user_account, token_hash, issued_at, expires_at)
    VALUES (v_user, token_hash(p_access_token), now(), now() + setting('access_token_lifetime'));
END $$;

-- Gives a staff member a short-lived token to open doors in buildings they may enter.
CREATE PROCEDURE issue_staff_access_token(p_token text, INOUT p_access_token text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
BEGIN
    IF NOT EXISTS (SELECT 1 FROM staff_role_assignments a
                   WHERE a.id_staff_member = v_staff AND a.starts_at <= now()
                       AND (a.ends_at IS NULL OR a.ends_at > now())
                     AND (staff_role_has_permission(a.id_staff_role, 'space.enter')
                          OR staff_role_has_permission(a.id_staff_role, 'space.enter_any'))) THEN
        PERFORM raise_rule('staff_permission', 'only staff with an entry permission get access tokens');
    END IF;
    p_access_token := new_token();
    INSERT INTO access_tokens (id_staff_member, token_hash, issued_at, expires_at)
    VALUES (v_staff, token_hash(p_access_token), now(), now() + setting('access_token_lifetime'));
END $$;

-- Called by a door: checks the access token, the right to be in the space and its capacity, and logs the
-- entry or exit.
CREATE PROCEDURE log_entry(p_access_token text, p_id_space bigint, p_direction entry_direction,
                           INOUT p_id_entry_log bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_problem text;
BEGIN
    PERFORM 1 FROM spaces WHERE id_space = p_id_space FOR UPDATE;
    v_problem := entry_problem(p_access_token, p_id_space, p_direction);
    IF v_problem IS NOT NULL THEN
        PERFORM raise_rule(v_problem, format('no %s through space %s', p_direction, p_id_space));
    END IF;
    INSERT INTO entry_logs (id_access_token, id_space, direction)
    VALUES ((SELECT id_access_token FROM access_tokens WHERE token_hash = token_hash(p_access_token)),
            p_id_space, p_direction)
    RETURNING id_entry_log INTO p_id_entry_log;
END $$;

COMMIT;