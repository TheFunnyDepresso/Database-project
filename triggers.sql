BEGIN TRANSACTION;

-- At commit, checks that every client touched in the transaction is exactly one user or one company.
CREATE FUNCTION trg_one_subtype_per_client() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        PERFORM check_client_subtype(NEW.id_client);
    END IF;
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        PERFORM check_client_subtype(OLD.id_client);
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER one_subtype_per_client AFTER INSERT ON clients
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_client();
CREATE CONSTRAINT TRIGGER one_subtype_per_client AFTER INSERT OR UPDATE OF id_client
    OR DELETE ON user_accounts
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_client();
CREATE CONSTRAINT TRIGGER one_subtype_per_client AFTER INSERT OR UPDATE OF id_client OR DELETE ON companies
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_client();

-- At commit, checks that every reservation touched is exactly one single or one periodic reservation.
CREATE FUNCTION trg_one_subtype_per_reservation() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        PERFORM check_reservation_subtype(NEW.id_reservation);
    END IF;
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        PERFORM check_reservation_subtype(OLD.id_reservation);
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER one_subtype_per_reservation AFTER INSERT ON reservations
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_reservation();
CREATE CONSTRAINT TRIGGER one_subtype_per_reservation
    AFTER INSERT OR UPDATE OF id_reservation OR DELETE ON single_reservations
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_reservation();
CREATE CONSTRAINT TRIGGER one_subtype_per_reservation
    AFTER INSERT OR UPDATE OF id_reservation OR DELETE ON periodic_reservations
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_reservation();

-- At commit, checks that every request touched is exactly one reservation request or one access request.
CREATE FUNCTION trg_one_subtype_per_request() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        PERFORM check_request_subtype(NEW.id_request);
    END IF;
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        PERFORM check_request_subtype(OLD.id_request);
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER one_subtype_per_request AFTER INSERT ON requests
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_request();
CREATE CONSTRAINT TRIGGER one_subtype_per_request
    AFTER INSERT OR UPDATE OF id_request OR DELETE ON reservation_requests
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_request();
CREATE CONSTRAINT TRIGGER one_subtype_per_request
    AFTER INSERT OR UPDATE OF id_request OR DELETE ON access_requests
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_request();

-- At commit, refuses an invoice left without any payment on it.
CREATE FUNCTION trg_invoice_has_items() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        PERFORM check_invoice_items(NEW.id_invoice);
    END IF;
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        PERFORM check_invoice_items(OLD.id_invoice);
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER invoice_has_items AFTER INSERT ON invoices
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_invoice_has_items();
CREATE CONSTRAINT TRIGGER invoice_has_items AFTER UPDATE OF id_invoice OR DELETE ON invoice_items
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_invoice_has_items();

-- At commit, checks that a new company has its owner.
CREATE FUNCTION trg_owner_from_company() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM check_company_owner(NEW.id_company);
    RETURN NULL;
END $$;

-- At commit, checks the company still has an owner when an owner's membership is added, ended or moved.
CREATE FUNCTION trg_owner_from_membership() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NOT membership_has_owner_role(OLD.id_membership) THEN
        RETURN NULL;
    END IF;
    PERFORM check_company_owner(OLD.id_company);
    IF TG_OP = 'UPDATE' AND NEW.id_company <> OLD.id_company THEN
        PERFORM check_company_owner(NEW.id_company);
    END IF;
    RETURN NULL;
END $$;

-- At commit, checks the company still has an owner when a role change gives or takes the owner role.
CREATE FUNCTION trg_owner_from_membership_role() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_id_membership bigint := CASE WHEN TG_OP = 'DELETE' THEN OLD.id_membership ELSE NEW.id_membership END;
BEGIN
    IF TG_OP = 'INSERT' AND NEW.id_company_role = owner_role() THEN
        RETURN NULL;
    END IF;
    IF NOT membership_has_owner_role(v_id_membership)
       AND NOT (TG_OP <> 'INSERT' AND OLD.id_company_role = owner_role()) THEN
        RETURN NULL;
    END IF;
    PERFORM check_company_owner(m.id_company) FROM memberships m WHERE m.id_membership = v_id_membership;
    IF TG_OP = 'UPDATE' AND NEW.id_membership <> OLD.id_membership THEN
        PERFORM check_company_owner(m.id_company) FROM memberships m
            WHERE m.id_membership = OLD.id_membership;
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER one_owner_per_company AFTER INSERT ON companies
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_owner_from_company();
CREATE CONSTRAINT TRIGGER one_owner_per_company
    AFTER UPDATE OF id_company, joined_on, removed_on OR DELETE ON memberships
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_owner_from_membership();
CREATE CONSTRAINT TRIGGER one_owner_per_company
    AFTER INSERT OR UPDATE OF id_membership, id_company_role, effective_at OR DELETE ON membership_roles
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_owner_from_membership_role();

-- At commit, checks someone is still system admin when the system admin role itself is changed.
CREATE FUNCTION trg_system_admin_from_role() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM check_system_admin();
    RETURN NULL;
END $$;

-- At commit, checks someone is still system admin when a system admin assignment starts, ends or moves.
CREATE FUNCTION trg_system_admin_from_assignment() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF OLD.id_staff_role = system_admin_role()
       OR (TG_OP = 'UPDATE' AND NEW.id_staff_role = system_admin_role()) THEN
        PERFORM check_system_admin();
    END IF;
    RETURN NULL;
END $$;

-- At commit, checks someone is still system admin when a system admin's employment dates change.
CREATE FUNCTION trg_system_admin_from_staff_member() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM staff_role_assignments
               WHERE id_staff_member = OLD.id_staff_member AND id_staff_role = system_admin_role()) THEN
        PERFORM check_system_admin();
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER one_system_admin AFTER INSERT OR UPDATE OF name ON staff_roles
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN (NEW.name = 'system admin')
    EXECUTE FUNCTION trg_system_admin_from_role();
CREATE CONSTRAINT TRIGGER one_system_admin
    AFTER UPDATE OF id_staff_role, id_staff_member, starts_at, ends_at OR DELETE ON staff_role_assignments
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_system_admin_from_assignment();
CREATE CONSTRAINT TRIGGER one_system_admin
    AFTER UPDATE OF employed_from, employed_until OR DELETE ON staff_members
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_system_admin_from_staff_member();

-- At commit, checks a currency still has all its prices after a currency or price change.
CREATE FUNCTION trg_currency_has_prices() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_TABLE_NAME = 'currencies' THEN
        PERFORM check_currency_prices(NEW.id_currency);
    ELSE
        PERFORM check_currency_prices(OLD.id_currency);
    END IF;
    RETURN NULL;
END $$;

-- At commit, checks a tier still has a price in every currency after a tier or price change.
CREATE FUNCTION trg_tier_has_prices() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_TABLE_NAME = 'tiers' THEN
        PERFORM check_tier_prices(NEW.id_tier);
    ELSE
        PERFORM check_tier_prices(OLD.id_tier);
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER currency_has_prices AFTER INSERT OR UPDATE OF retired_on ON currencies
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_currency_has_prices();
CREATE CONSTRAINT TRIGGER currency_has_prices AFTER UPDATE OF id_currency OR DELETE ON token_prices
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_currency_has_prices();
CREATE CONSTRAINT TRIGGER currency_has_prices AFTER UPDATE OF id_currency, id_tier OR DELETE ON tier_prices
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_currency_has_prices();
CREATE CONSTRAINT TRIGGER tier_has_prices AFTER INSERT OR UPDATE OF retired_on ON tiers
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_tier_has_prices();
CREATE CONSTRAINT TRIGGER tier_has_prices AFTER UPDATE OF id_currency, id_tier OR DELETE ON tier_prices
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_tier_has_prices();

-- Starts a subscription now and copies the current period length onto it, so later setting changes don't
-- move its periods.
CREATE FUNCTION trg_subscription_start() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NEW.starts_at <> now() THEN
        PERFORM raise_rule('subscription_starts_now',
            format('a subscription should start now, not at %s', NEW.starts_at));
    END IF;
    NEW.period_length := setting('subscription_period');
    RETURN NEW;
END $$;

CREATE TRIGGER trg_subscription_start BEFORE INSERT ON subscriptions
    FOR EACH ROW EXECUTE FUNCTION trg_subscription_start();

-- Makes sure a subscription period starts on the subscription's period grid and comes from a paid payment
-- of that period.
CREATE FUNCTION trg_period_grid() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_sub subscriptions%ROWTYPE;
    v_pay payments%ROWTYPE;
BEGIN
    SELECT * INTO v_sub FROM subscriptions WHERE id_subscription = NEW.id_subscription;
    SELECT * INTO v_pay FROM payments WHERE id_payment = NEW.id_payment;
    IF NOT on_period_grid(v_sub.starts_at, v_sub.period_length, NEW.starts_at) THEN
        PERFORM raise_rule('period_on_grid',
            format('period %s is not on the 30-day grid of subscription %s', NEW.starts_at,
                NEW.id_subscription));
    END IF;
    IF NOT EXISTS (SELECT 1 FROM subscription_periods WHERE id_subscription = NEW.id_subscription)
       AND NEW.starts_at <> v_sub.starts_at THEN
        PERFORM raise_rule('period_on_grid', 'the first period starts on the subscription start');
    END IF;
    IF v_pay.status <> 'paid' OR v_pay.id_subscription IS DISTINCT FROM NEW.id_subscription
       OR v_pay.period_starts_at IS DISTINCT FROM NEW.starts_at THEN
        PERFORM raise_rule('period_from_payment',
            format('period %s needs a paid payment for it', NEW.starts_at));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_period_grid BEFORE INSERT ON subscription_periods
    FOR EACH ROW EXECUTE FUNCTION trg_period_grid();

-- Accepts only a named time zone a whole number of hours from UTC, and refuses to change it while the
-- building has reservations ahead.
CREATE FUNCTION trg_check_time_zone() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = NEW.time_zone
                   AND extract(minute FROM utc_offset) = 0 AND extract(second FROM utc_offset) = 0) THEN
        PERFORM raise_rule('whole_hour_time_zone',
            format('%s is not a known time zone a whole number of hours from UTC', NEW.time_zone));
    END IF;
    IF TG_OP = 'UPDATE' AND NEW.time_zone <> OLD.time_zone AND EXISTS (
        SELECT 1 FROM single_reservations s
        WHERE space_building(s.id_space) = NEW.id_building
          AND s.status IN ('confirmed', 'unpaid') AND s.ends_at > now()
        UNION ALL
        SELECT 1 FROM periodic_reservations p
        WHERE space_building(p.id_space) = NEW.id_building
          AND p.status <> 'ended' AND (p.ends_on IS NULL OR p.ends_on >= current_date)) THEN
        PERFORM raise_rule('time_zone_frozen',
            format('building %s has active or future reservations', NEW.id_building));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_check_time_zone BEFORE INSERT OR UPDATE OF time_zone ON buildings
    FOR EACH ROW EXECUTE FUNCTION trg_check_time_zone();

-- Refuses a company role that would end up inheriting from itself.
CREATE FUNCTION trg_no_company_role_cycle() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NEW.id_inherits_from_company_role IS NOT NULL AND EXISTS (
        WITH RECURSIVE up AS (
            SELECT NEW.id_inherits_from_company_role AS id
            UNION
            SELECT r.id_inherits_from_company_role FROM company_roles r JOIN up ON r.id_company_role = up.id
            WHERE r.id_inherits_from_company_role IS NOT NULL
        ) SELECT 1 FROM up WHERE id = NEW.id_company_role) THEN
        PERFORM raise_rule('no_role_cycle',
            format('company role %s would inherit from itself', NEW.id_company_role));
    END IF;
    RETURN NEW;
END $$;

-- Refuses a staff role that would end up inheriting from itself.
CREATE FUNCTION trg_no_staff_role_cycle() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NEW.id_inherits_from_staff_role IS NOT NULL AND EXISTS (
        WITH RECURSIVE up AS (
            SELECT NEW.id_inherits_from_staff_role AS id
            UNION
            SELECT r.id_inherits_from_staff_role FROM staff_roles r JOIN up ON r.id_staff_role = up.id
            WHERE r.id_inherits_from_staff_role IS NOT NULL
        ) SELECT 1 FROM up WHERE id = NEW.id_staff_role) THEN
        PERFORM raise_rule('no_role_cycle', format('staff role %s would inherit from itself',
            NEW.id_staff_role));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_no_role_cycle BEFORE INSERT OR UPDATE OF id_inherits_from_company_role ON company_roles
    FOR EACH ROW EXECUTE FUNCTION trg_no_company_role_cycle();
CREATE TRIGGER trg_no_role_cycle BEFORE INSERT OR UPDATE OF id_inherits_from_staff_role ON staff_roles
    FOR EACH ROW EXECUTE FUNCTION trg_no_staff_role_cycle();

-- Allows only the planned status moves (for example unpaid to confirmed) on every table that has a status.
CREATE FUNCTION trg_status_transition() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_start text[];
    v_moves text[];
BEGIN
    CASE TG_TABLE_NAME
        WHEN 'user_accounts' THEN
            v_start := '{unverified}';
            v_moves := '{unverified>active,active>blocked,blocked>active}';
        WHEN 'companies' THEN
            v_start := '{active}';
            v_moves := '{active>blocked,blocked>active}';
        WHEN 'invitations' THEN
            v_start := '{pending}';
            v_moves := '{pending>accepted,pending>declined}';
        WHEN 'requests' THEN
            v_start := '{pending}';
            v_moves := '{pending>granted,pending>rejected}';
        WHEN 'payments' THEN
            v_start := '{pending}';
            v_moves := '{pending>paid,pending>failed}';
        WHEN 'single_reservations' THEN
            v_start := '{confirmed,unpaid}';
            v_moves := '{confirmed>cancelled,confirmed>completed,unpaid>confirmed,unpaid>cancelled,unpaid>expired}';
        WHEN 'periodic_reservations' THEN
            v_start := '{active}';
            v_moves := '{active>payment_overdue,active>ended,payment_overdue>active,payment_overdue>ended}';
    END CASE;
    IF TG_OP = 'INSERT' THEN
        IF NOT NEW.status::text = ANY (v_start) THEN
            PERFORM raise_rule('status_transition',
                format('a new %s row starts as %s, not %s', TG_TABLE_NAME,
                    array_to_string(v_start, ' or '), NEW.status));
        END IF;
    ELSIF NEW.status <> OLD.status AND NOT (OLD.status::text || '>' || NEW.status::text) = ANY (v_moves) THEN
        PERFORM raise_rule('status_transition',
            format('%s can''t move from %s to %s', TG_TABLE_NAME, OLD.status, NEW.status));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_status_transition BEFORE INSERT OR UPDATE OF status ON user_accounts
    FOR EACH ROW EXECUTE FUNCTION trg_status_transition();
CREATE TRIGGER trg_status_transition BEFORE INSERT OR UPDATE OF status ON companies
    FOR EACH ROW EXECUTE FUNCTION trg_status_transition();
CREATE TRIGGER trg_status_transition BEFORE INSERT OR UPDATE OF status ON invitations
    FOR EACH ROW EXECUTE FUNCTION trg_status_transition();
CREATE TRIGGER trg_status_transition BEFORE INSERT OR UPDATE OF status ON requests
    FOR EACH ROW EXECUTE FUNCTION trg_status_transition();
CREATE TRIGGER trg_status_transition BEFORE INSERT OR UPDATE OF status ON payments
    FOR EACH ROW EXECUTE FUNCTION trg_status_transition();
CREATE TRIGGER trg_status_transition BEFORE INSERT OR UPDATE OF status ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_status_transition();
CREATE TRIGGER trg_status_transition BEFORE INSERT OR UPDATE OF status ON periodic_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_status_transition();

-- Checks how a reservation was made: an individual's has no request or membership, a company's has exactly
-- one, a granted request or a current member.
CREATE FUNCTION trg_booking_path() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_company bigint := client_company(NEW.id_client);
BEGIN
    IF v_company IS NULL THEN
        IF NEW.id_reservation_request IS NOT NULL OR NEW.id_made_by_membership IS NOT NULL THEN
            PERFORM raise_rule('booking_path', 'an individual booking has no request and no membership');
        END IF;
        RETURN NEW;
    END IF;
    IF num_nonnulls(NEW.id_reservation_request, NEW.id_made_by_membership) <> 1 THEN
        PERFORM raise_rule('booking_path',
            'a company booking needs exactly one of a request or a membership');
    END IF;
    IF NEW.id_reservation_request IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM reservation_requests rr JOIN requests q ON q.id_request = rr.id_request
        WHERE rr.id_reservation_request = NEW.id_reservation_request
          AND q.status = 'granted' AND q.id_receiver_company = v_company) THEN
        PERFORM raise_rule('booking_path', 'the reservation request is not granted for this company');
    END IF;
    IF NEW.id_made_by_membership IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM memberships m WHERE m.id_membership = NEW.id_made_by_membership
            AND m.id_company = v_company) THEN
        PERFORM raise_rule('booking_path', 'the membership belongs to another company');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_booking_path BEFORE INSERT ON reservations
    FOR EACH ROW EXECUTE FUNCTION trg_booking_path();

-- Refuses changing a reservation's client, booking path or creation time once it exists.
CREATE FUNCTION trg_reservation_kept() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF (NEW.id_client, NEW.id_reservation_request, NEW.id_made_by_membership, NEW.created_at)
       IS DISTINCT FROM (OLD.id_client, OLD.id_reservation_request, OLD.id_made_by_membership,
           OLD.created_at) THEN
        PERFORM raise_rule('reservation_kept',
            'a reservation keeps its client, booking path and creation time');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_reservation_kept BEFORE UPDATE ON reservations
    FOR EACH ROW EXECUTE FUNCTION trg_reservation_kept();

-- Refuses a company booking made through a membership that isn't current.
CREATE FUNCTION trg_booking_member() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_res reservations%ROWTYPE;
BEGIN
    SELECT * INTO v_res FROM reservations WHERE id_reservation = NEW.id_reservation;
    IF TG_TABLE_NAME = 'single_reservations' AND NEW.id_periodic_reservation IS NOT NULL THEN
        IF NOT EXISTS (SELECT 1 FROM periodic_reservations p
            JOIN reservations rp ON rp.id_reservation = p.id_reservation
                       WHERE p.id_periodic_reservation = NEW.id_periodic_reservation
                         AND rp.id_made_by_membership IS NOT DISTINCT FROM v_res.id_made_by_membership
                         AND v_res.id_reservation_request IS NULL) THEN
            PERFORM raise_rule('booking_path', 'a repeat has the booking path of its periodic reservation');
        END IF;
        RETURN NEW;
    END IF;
    IF v_res.id_made_by_membership IS NOT NULL
       AND NOT membership_current(v_res.id_made_by_membership, v_res.created_at::date) THEN
        PERFORM raise_rule('booking_path', 'the membership is not a current member of this company');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_booking_member BEFORE INSERT ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_booking_member();
CREATE TRIGGER trg_booking_member BEFORE INSERT ON periodic_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_booking_member();

-- Makes sure a repeat falls on its periodic reservation's weekday, times and dates, and that its time and
-- link never change.
CREATE FUNCTION trg_repeat_match() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NEW.id_periodic_reservation IS NULL THEN
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE' THEN
        IF (NEW.starts_at, NEW.ends_at, NEW.id_periodic_reservation)
           IS DISTINCT FROM (OLD.starts_at, OLD.ends_at, OLD.id_periodic_reservation) THEN
            PERFORM raise_rule('repeat_match', 'a repeat keeps its periodic reservation and its time');
        END IF;
        RETURN NEW;
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM reservations rs
        JOIN periodic_reservations p ON p.id_periodic_reservation = NEW.id_periodic_reservation
        JOIN reservations rp ON rp.id_reservation = p.id_reservation
        WHERE rs.id_reservation = NEW.id_reservation
          AND rs.id_client = rp.id_client AND NEW.id_space = p.id_space) THEN
        PERFORM raise_rule('repeat_match', 'a repeat has the client and space of its periodic reservation');
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM periodic_reservations p
        CROSS JOIN LATERAL (SELECT (NEW.starts_at AT TIME ZONE space_time_zone(p.id_space)) AS ls,
                                   (NEW.ends_at AT TIME ZONE space_time_zone(p.id_space)) AS le) t
        WHERE p.id_periodic_reservation = NEW.id_periodic_reservation
          AND extract(isodow FROM t.ls) = p.weekday
          AND t.ls::time = p.start_time AND t.le::time = p.end_time AND t.le::date = t.ls::date
          AND t.ls::date >= p.starts_on AND (p.ends_on IS NULL OR t.ls::date <= p.ends_on)) THEN
        PERFORM raise_rule('repeat_match',
            'a repeat falls on a weekday, time and date of its periodic reservation');
    END IF;
    IF EXISTS (SELECT 1 FROM periodic_reservations
               WHERE id_periodic_reservation = NEW.id_periodic_reservation AND status = 'ended') THEN
        PERFORM raise_rule('repeat_match', 'an ended periodic reservation creates no repeats');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_repeat_match BEFORE INSERT OR UPDATE OF starts_at, ends_at,
    id_periodic_reservation ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_repeat_match();

-- Makes sure a booking from a request is on the requested space, and that no booking ever changes space.
CREATE FUNCTION trg_request_space() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'UPDATE' AND NEW.id_space <> OLD.id_space THEN
        PERFORM raise_rule('space_kept', 'the space of a reservation never changes');
    END IF;
    IF EXISTS (SELECT 1 FROM reservations r JOIN reservation_requests rr
                   ON rr.id_reservation_request = r.id_reservation_request
               WHERE r.id_reservation = NEW.id_reservation AND rr.id_space <> NEW.id_space) THEN
        PERFORM raise_rule('request_space', 'a booking from a reservation request uses the requested space');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_request_space BEFORE INSERT OR UPDATE OF id_space ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_request_space();
CREATE TRIGGER trg_request_space BEFORE INSERT OR UPDATE OF id_space ON periodic_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_request_space();

-- Checks where an access grant comes from: on a company booking exactly one of a granted access request or
-- a member allowed to give access.
CREATE FUNCTION trg_grant_source() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_res reservations%ROWTYPE;
    v_company bigint;
BEGIN
    SELECT * INTO v_res FROM reservations WHERE id_reservation = NEW.id_reservation;
    v_company := client_company(v_res.id_client);
    IF v_company IS NULL THEN
        IF NEW.id_access_request IS NOT NULL OR NEW.id_given_by_membership IS NOT NULL
            OR NEW.id_user_group IS NOT NULL THEN
            PERFORM raise_rule('grant_source',
                'a grant on an individual reservation has no source and no group');
        END IF;
        RETURN NEW;
    END IF;
    IF num_nonnulls(NEW.id_access_request, NEW.id_given_by_membership) <> 1 THEN
        PERFORM raise_rule('grant_source',
            'a company grant needs exactly one of an access request or a member');
    END IF;
    IF NEW.id_access_request IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM access_requests a JOIN requests q ON q.id_request = a.id_request
        WHERE a.id_access_request = NEW.id_access_request AND q.status = 'granted'
          AND q.id_receiver_company = v_company AND a.id_space = reservation_space(NEW.id_reservation)
          AND a.starts_at = NEW.starts_at AND a.ends_at = NEW.ends_at
          AND a.id_user_account IS NOT DISTINCT FROM NEW.id_receiver_user_account
          AND a.id_user_group IS NOT DISTINCT FROM NEW.id_user_group) THEN
        PERFORM raise_rule('grant_source', 'the access request is not granted or doesn''t match the grant');
    END IF;
    IF NEW.id_given_by_membership IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM memberships m WHERE m.id_membership = NEW.id_given_by_membership
          AND m.id_company = v_company AND membership_current(m.id_membership, current_date)
          AND company_role_has_permission(membership_role_at(m.id_membership, now()), 'access.grant')) THEN
        PERFORM raise_rule('grant_source', 'the giving member is not current or may not grant access');
    END IF;
    IF NEW.id_user_group IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM user_groups g WHERE g.id_user_group = NEW.id_user_group
            AND g.id_company = v_company) THEN
        PERFORM raise_rule('grant_source', 'the user group belongs to another company');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_grant_source BEFORE INSERT ON access_grants
    FOR EACH ROW EXECUTE FUNCTION trg_grant_source();

-- Runs every booking rule on a confirmed or unpaid single when it is created or changed.
CREATE FUNCTION trg_booking_check_single() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NEW.status IN ('confirmed', 'unpaid') THEN
        PERFORM check_single_booking(NEW.id_space, NEW.starts_at, NEW.ends_at,
            CASE WHEN TG_OP = 'UPDATE' THEN NEW.id_single_reservation END, NEW.id_periodic_reservation);
    END IF;
    RETURN NEW;
END $$;

-- Runs the booking rules on a periodic reservation, including the overlap with other periodic reservations
-- on the same space and weekday.
CREATE FUNCTION trg_booking_check_periodic() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_space bigint := NEW.id_space;
    v_hours opening_hours%ROWTYPE;
BEGIN
    IF NEW.status = 'ended' THEN
        RETURN NEW;
    END IF;
    PERFORM 1 FROM spaces WHERE id_space = v_space FOR UPDATE;
    IF space_retired_on(v_space) <= NEW.starts_on THEN
        PERFORM raise_rule('space_not_retired', format('space %s is retired by %s', v_space, NEW.starts_on));
    END IF;
    SELECT * INTO v_hours FROM opening_hours
    WHERE id_building = space_building(v_space) AND weekday = NEW.weekday AND valid_from <= NEW.starts_on
    ORDER BY valid_from DESC LIMIT 1;
    IF NOT FOUND OR NEW.start_time < v_hours.opens_at OR NEW.end_time > v_hours.closes_at THEN
        PERFORM raise_rule('booking_within_hours',
            format('space %s is not open then on weekday %s', v_space, NEW.weekday));
    END IF;
    IF EXISTS (SELECT 1 FROM periodic_reservations p
               WHERE p.id_space = v_space AND p.status <> 'ended'
                 AND p.id_periodic_reservation IS DISTINCT FROM
                     CASE WHEN TG_OP = 'UPDATE' THEN NEW.id_periodic_reservation END
                 AND p.weekday = NEW.weekday
                 AND p.start_time < NEW.end_time AND p.end_time > NEW.start_time
                 AND daterange(p.starts_on, p.ends_on, '[]') && daterange(NEW.starts_on, NEW.ends_on,
                     '[]')) THEN
        PERFORM raise_rule('no_booking_overlap',
            format('space %s already has a periodic reservation then', v_space));
    END IF;
    RETURN NEW;
END $$;

-- Runs the booking rules on a reservation request, so a request that could never be granted is refused at
-- once.
CREATE FUNCTION trg_booking_check_request() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_rr reservation_requests%ROWTYPE;
BEGIN
    IF NEW.status = 'granted' AND OLD.status <> 'granted' THEN
        SELECT * INTO v_rr FROM reservation_requests WHERE id_request = NEW.id_request;
        IF FOUND THEN
            PERFORM check_single_booking(v_rr.id_space, v_rr.starts_at, v_rr.ends_at, NULL, NULL);
        END IF;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_booking_check BEFORE INSERT OR UPDATE OF starts_at, ends_at ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_booking_check_single();
CREATE TRIGGER trg_booking_check
    BEFORE INSERT OR UPDATE OF start_time, end_time, weekday, starts_on, ends_on,
        status ON periodic_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_booking_check_periodic();
CREATE TRIGGER trg_booking_check BEFORE UPDATE OF status ON requests
    FOR EACH ROW EXECUTE FUNCTION trg_booking_check_request();

-- When a building closes for a day or a space goes out of order, cancels the singles it hits with a full
-- return.
CREATE FUNCTION trg_space_unavailable() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_TABLE_NAME = 'out_of_order_periods' THEN
        PERFORM 1 FROM spaces WHERE id_space = NEW.id_space FOR UPDATE;
        UPDATE single_reservations s SET status = 'cancelled', cancelled_at = now(),
               cancel_reason = 'space out of order'
        WHERE s.id_space = NEW.id_space
          AND s.status IN ('confirmed', 'unpaid')
          AND tstzrange(s.starts_at, s.ends_at) && tstzrange(NEW.starts_at, NEW.ends_at);
    ELSE
        PERFORM 1 FROM spaces WHERE space_building(id_space) = NEW.id_building ORDER BY id_space FOR UPDATE;
        UPDATE single_reservations s SET status = 'cancelled', cancelled_at = now(),
               cancel_reason = 'building closed'
        WHERE space_building(s.id_space) = NEW.id_building
          AND s.status IN ('confirmed', 'unpaid')
          AND (s.starts_at AT TIME ZONE space_time_zone(s.id_space))::date = NEW.closed_on;
    END IF;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_space_unavailable AFTER INSERT OR UPDATE ON out_of_order_periods
    FOR EACH ROW EXECUTE FUNCTION trg_space_unavailable();
CREATE TRIGGER trg_space_unavailable AFTER INSERT OR UPDATE ON closed_days
    FOR EACH ROW EXECUTE FUNCTION trg_space_unavailable();

-- Takes allowance from the right period when a single is confirmed or moved, and moves it between periods
-- when the start changes.
CREATE FUNCTION trg_allowance() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_client bigint := (SELECT id_client FROM reservations WHERE id_reservation = NEW.id_reservation);
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.status = 'confirmed' THEN
            PERFORM take_allowance(v_client, NEW.starts_at, NEW.allowance_part, NEW.id_single_reservation);
        END IF;
    ELSIF OLD.status = 'unpaid' AND NEW.status = 'confirmed' THEN
        PERFORM take_allowance(v_client, NEW.starts_at, NEW.allowance_part, NEW.id_single_reservation);
    ELSIF OLD.status = 'confirmed' AND NEW.status = 'confirmed'
          AND (NEW.starts_at, NEW.allowance_part) IS DISTINCT FROM (OLD.starts_at, OLD.allowance_part) THEN
        PERFORM take_allowance(v_client, OLD.starts_at, -OLD.allowance_part, NEW.id_single_reservation);
        PERFORM take_allowance(v_client, NEW.starts_at, NEW.allowance_part, NEW.id_single_reservation);
    END IF;
    RETURN NULL;
END $$;

-- Gives the tokens and allowance of a cancelled confirmed single back, unless it was cancelled because the
-- client was blocked.
CREATE FUNCTION trg_cancel_return() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_spent integer;
BEGIN
    IF NOT (NEW.status = 'cancelled' AND OLD.status = 'confirmed') THEN
        RETURN NULL;
    END IF;
    SELECT coalesce(sum(token_change), 0) INTO v_spent FROM token_balance_entries
    WHERE id_single_reservation = NEW.id_single_reservation;
    IF NEW.bought_part > 0 AND v_spent = -NEW.bought_part
        AND NEW.cancel_reason IS DISTINCT FROM 'client blocked' THEN
        INSERT INTO token_balance_entries (id_single_reservation, token_change)
        VALUES (NEW.id_single_reservation, NEW.bought_part);
    END IF;
    IF NEW.allowance_part > 0 AND NEW.cancel_reason IS DISTINCT FROM 'client blocked' THEN
        UPDATE subscription_periods SET allowance_left = allowance_left + NEW.allowance_part
        WHERE id_subscription_period = booking_period(NEW.id_single_reservation);
    END IF;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_allowance AFTER INSERT OR UPDATE OF status, starts_at,
    allowance_part ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_allowance();
CREATE TRIGGER trg_cancel_return AFTER UPDATE OF status ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_cancel_return();

-- When a payment is paid, adds the bought tokens or opens the paid subscription period; when it fails, ends
-- the subscription it was for.
CREATE FUNCTION trg_payment_result() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_sub subscriptions%ROWTYPE;
BEGIN
    IF NEW.status = OLD.status THEN
        RETURN NULL;
    END IF;
    IF NEW.status = 'paid' AND NEW.id_token_purchase IS NOT NULL THEN
        INSERT INTO token_balance_entries (id_token_purchase, token_change)
        SELECT id_token_purchase, token_count
            FROM token_purchases WHERE id_token_purchase = NEW.id_token_purchase;
    ELSIF NEW.status = 'paid' AND NEW.id_subscription IS NOT NULL THEN
        SELECT * INTO v_sub FROM subscriptions WHERE id_subscription = NEW.id_subscription;
        INSERT INTO subscription_periods (id_subscription, id_payment, starts_at, allowance_left,
            price_charged)
        VALUES (NEW.id_subscription, NEW.id_payment, NEW.period_starts_at,
                tier_allowance(v_sub.id_tier, NEW.period_starts_at::date),
                NEW.amount);
    ELSIF NEW.status = 'failed' AND NEW.id_subscription IS NOT NULL THEN
        UPDATE subscriptions
        SET ends_at = greatest(NEW.period_starts_at, starts_at), end_reason = 'unpaid'
        WHERE id_subscription = NEW.id_subscription AND ends_at IS NULL;
    END IF;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_payment_result AFTER UPDATE OF status ON payments
    FOR EACH ROW EXECUTE FUNCTION trg_payment_result();

-- Makes sure a token entry is right: a purchase adds its count once it is paid, and a single's entries
-- always total either its bought part or nothing.
CREATE FUNCTION trg_token_entry_amount() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_single single_reservations%ROWTYPE;
    v_total integer;
BEGIN
    IF NEW.id_token_purchase IS NOT NULL THEN
        IF NEW.token_change <> (SELECT token_count
            FROM token_purchases WHERE id_token_purchase = NEW.id_token_purchase)
           OR NOT EXISTS (SELECT 1 FROM payments WHERE id_token_purchase = NEW.id_token_purchase
               AND status = 'paid') THEN
            PERFORM raise_rule('token_entry_amount',
                'a purchase adds its token count once its payment is paid');
        END IF;
    ELSE
        SELECT * INTO v_single FROM single_reservations
            WHERE id_single_reservation = NEW.id_single_reservation;
        SELECT coalesce(sum(token_change), 0) + NEW.token_change INTO v_total
        FROM token_balance_entries WHERE id_single_reservation = NEW.id_single_reservation;
        IF v_total NOT IN (0, -v_single.bought_part) THEN
            PERFORM raise_rule('token_entry_amount',
                format('entries of single %s must total %s or 0', NEW.id_single_reservation,
                    -v_single.bought_part));
        END IF;
    END IF;
    RETURN NEW;
END $$;

-- Keeps the client's cached token balance equal to the sum of their token entries.
CREATE FUNCTION trg_token_balance() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    UPDATE clients SET token_balance = token_balance + NEW.token_change
    WHERE id_client = coalesce(
        (SELECT id_client FROM token_purchases WHERE id_token_purchase = NEW.id_token_purchase),
        (SELECT r.id_client FROM single_reservations s
            JOIN reservations r ON r.id_reservation = s.id_reservation
         WHERE s.id_single_reservation = NEW.id_single_reservation));
    RETURN NULL;
END $$;

CREATE TRIGGER trg_token_entry_amount BEFORE INSERT ON token_balance_entries
    FOR EACH ROW EXECUTE FUNCTION trg_token_entry_amount();
CREATE TRIGGER trg_token_balance AFTER INSERT ON token_balance_entries
    FOR EACH ROW EXECUTE FUNCTION trg_token_balance();

-- Fills a token purchase's unit price and total from today's token price and keeps them unchanged
-- afterwards.
CREATE FUNCTION trg_price_snapshot() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_price numeric(12,2);
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF (NEW.id_client, NEW.id_currency, NEW.token_count, NEW.unit_price, NEW.total, NEW.purchased_at)
           IS DISTINCT FROM (OLD.id_client, OLD.id_currency, OLD.token_count,
               OLD.unit_price, OLD.total, OLD.purchased_at) THEN
            PERFORM raise_rule('price_snapshot_frozen', 'a token purchase never changes');
        END IF;
        RETURN NEW;
    END IF;
    v_price := token_price(NEW.id_currency, NEW.purchased_at::date);
    IF v_price IS NULL THEN
        PERFORM raise_rule('price_snapshot', format('no token price is valid in %s', NEW.id_currency));
    END IF;
    NEW.unit_price := v_price;
    NEW.total := NEW.token_count * v_price;
    RETURN NEW;
END $$;

-- Keeps the price charged for a subscription period unchanged once the period exists.
CREATE FUNCTION trg_period_snapshot_frozen() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF (NEW.id_subscription, NEW.id_payment, NEW.starts_at, NEW.price_charged)
       IS DISTINCT FROM (OLD.id_subscription, OLD.id_payment, OLD.starts_at, OLD.price_charged) THEN
        PERFORM raise_rule('price_snapshot_frozen', 'only allowance_left of a period changes');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_price_snapshot BEFORE INSERT OR UPDATE ON token_purchases
    FOR EACH ROW EXECUTE FUNCTION trg_price_snapshot();
CREATE TRIGGER trg_period_snapshot_frozen BEFORE UPDATE ON subscription_periods
    FOR EACH ROW EXECUTE FUNCTION trg_period_snapshot_frozen();

-- Makes sure a payment equals what it pays for: the purchase total, or the tier price at the period start,
-- in a currency that isn't retired.
CREATE FUNCTION trg_payment_matches_item() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_purchase token_purchases%ROWTYPE;
    v_sub subscriptions%ROWTYPE;
    v_price numeric(12,2);
BEGIN
    IF NEW.id_token_purchase IS NOT NULL THEN
        SELECT * INTO v_purchase FROM token_purchases WHERE id_token_purchase = NEW.id_token_purchase;
        IF NEW.amount <> v_purchase.total OR NEW.id_currency <> v_purchase.id_currency THEN
            PERFORM raise_rule('payment_matches_item',
                'a token payment equals the purchase total and currency');
        END IF;
        IF currency_retired(NEW.id_currency, current_date) THEN
            PERFORM raise_rule('currency_not_retired', format('%s is retired', NEW.id_currency));
        END IF;
        RETURN NEW;
    END IF;
    SELECT * INTO v_sub FROM subscriptions WHERE id_subscription = NEW.id_subscription;
    IF NEW.id_currency <> v_sub.id_currency THEN
        PERFORM raise_rule('payment_matches_item', 'a period payment is in the subscription currency');
    END IF;
    IF NOT on_period_grid(v_sub.starts_at, v_sub.period_length, NEW.period_starts_at) THEN
        PERFORM raise_rule('period_on_grid',
            format('%s is not a period start of the subscription', NEW.period_starts_at));
    END IF;
    IF currency_retired(NEW.id_currency, current_date) AND v_sub.starts_at >=
       (SELECT retired_on FROM currencies WHERE id_currency = NEW.id_currency) THEN
        PERFORM raise_rule('currency_not_retired', format('%s is retired', NEW.id_currency));
    END IF;
    v_price := tier_price(v_sub.id_tier, v_sub.id_currency, NEW.period_starts_at::date);
    IF v_price IS NULL OR NEW.amount <> v_price THEN
        PERFORM raise_rule('payment_matches_item', format('a period payment equals the tier price %s',
            v_price));
    END IF;
    RETURN NEW;
END $$;

-- Never deletes a payment, and lets it change only its status, payment date and provider number.
CREATE FUNCTION trg_payment_update() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        PERFORM raise_rule('payment_kept', 'payments are never deleted');
    END IF;
    IF (NEW.amount, NEW.id_currency, NEW.id_token_purchase, NEW.id_subscription, NEW.period_starts_at,
        NEW.due_on)
       IS DISTINCT FROM (OLD.amount, OLD.id_currency,
           OLD.id_token_purchase, OLD.id_subscription, OLD.period_starts_at, OLD.due_on) THEN
        PERFORM raise_rule('payment_kept',
            'only the status, payment date and provider number of a payment change');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_payment_matches_item BEFORE INSERT ON payments
    FOR EACH ROW EXECUTE FUNCTION trg_payment_matches_item();
CREATE TRIGGER trg_payment_update BEFORE UPDATE OR DELETE ON payments
    FOR EACH ROW EXECUTE FUNCTION trg_payment_update();

-- Never lets a price, allowance, token cost or opening hours row change once it is valid; a change is a new
-- row from a later date.
CREATE FUNCTION trg_dated_values_frozen() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF OLD.valid_from <= current_date OR (TG_OP = 'UPDATE' AND NEW.valid_from <= current_date) THEN
        PERFORM raise_rule('dated_values_frozen',
            format('a row of %s can change only before it becomes valid; add a new one instead',
                TG_TABLE_NAME));
    END IF;
    RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END $$;

-- Refuses new prices, purchases, subscriptions and staff payments in a retired currency.
CREATE FUNCTION trg_retired_currency() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF currency_retired(NEW.id_currency, current_date) THEN
        PERFORM raise_rule('currency_not_retired', format('%s is retired', NEW.id_currency));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_dated_values_frozen BEFORE UPDATE OR DELETE ON tier_prices
    FOR EACH ROW EXECUTE FUNCTION trg_dated_values_frozen();
CREATE TRIGGER trg_dated_values_frozen BEFORE UPDATE OR DELETE ON token_prices
    FOR EACH ROW EXECUTE FUNCTION trg_dated_values_frozen();
CREATE TRIGGER trg_dated_values_frozen BEFORE UPDATE OR DELETE ON space_token_costs
    FOR EACH ROW EXECUTE FUNCTION trg_dated_values_frozen();
CREATE TRIGGER trg_dated_values_frozen BEFORE UPDATE OR DELETE ON tier_allowances
    FOR EACH ROW EXECUTE FUNCTION trg_dated_values_frozen();
CREATE TRIGGER trg_dated_values_frozen BEFORE UPDATE OR DELETE ON opening_hours
    FOR EACH ROW EXECUTE FUNCTION trg_dated_values_frozen();
CREATE TRIGGER trg_retired_currency BEFORE INSERT ON tier_prices
    FOR EACH ROW EXECUTE FUNCTION trg_retired_currency();
CREATE TRIGGER trg_retired_currency BEFORE INSERT ON token_prices
    FOR EACH ROW EXECUTE FUNCTION trg_retired_currency();
CREATE TRIGGER trg_retired_currency BEFORE INSERT ON token_purchases
    FOR EACH ROW EXECUTE FUNCTION trg_retired_currency();
CREATE TRIGGER trg_retired_currency BEFORE INSERT ON subscriptions
    FOR EACH ROW EXECUTE FUNCTION trg_retired_currency();
CREATE TRIGGER trg_retired_currency BEFORE INSERT ON staff_payments
    FOR EACH ROW EXECUTE FUNCTION trg_retired_currency();

-- Makes sure an invoice only lists paid payments of its own client.
CREATE FUNCTION trg_invoice_payments() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF payment_client(NEW.id_payment) <> (SELECT id_client FROM invoices
        WHERE id_invoice = NEW.id_invoice) THEN
        PERFORM raise_rule('invoice_payments', 'an invoice only holds payments of its own client');
    END IF;
    IF EXISTS (SELECT 1 FROM invoice_items i JOIN payments p ON p.id_payment = i.id_payment
               WHERE i.id_invoice = NEW.id_invoice AND i.id_invoice_item IS DISTINCT FROM NEW.id_invoice_item
                 AND p.id_currency <> (SELECT id_currency FROM payments
                     WHERE id_payment = NEW.id_payment)) THEN
        PERFORM raise_rule('invoice_payments', 'all payments on an invoice are in one currency');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_invoice_payments BEFORE INSERT OR UPDATE ON invoice_items
    FOR EACH ROW EXECUTE FUNCTION trg_invoice_payments();

-- Issues an invoice now and keeps it unchanged afterwards.
CREATE FUNCTION trg_invoice_frozen() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.issued_at <> now() THEN
            PERFORM raise_rule('invoice_issued_now',
                format('an invoice is issued now, not at %s', NEW.issued_at));
        END IF;
        RETURN NEW;
    END IF;
    IF OLD.issued_at <> now() THEN
        PERFORM raise_rule('invoice_frozen', format('invoice %s is already issued', OLD.id_invoice));
    END IF;
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END $$;

-- Keeps the payments on an issued invoice unchanged.
CREATE FUNCTION trg_invoice_items_frozen() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE')
       AND (SELECT issued_at FROM invoices WHERE id_invoice = OLD.id_invoice) <> now() THEN
        PERFORM raise_rule('invoice_frozen', format('invoice %s is already issued', OLD.id_invoice));
    END IF;
    IF TG_OP IN ('INSERT', 'UPDATE')
       AND (SELECT issued_at FROM invoices WHERE id_invoice = NEW.id_invoice) <> now() THEN
        PERFORM raise_rule('invoice_frozen', format('invoice %s is already issued', NEW.id_invoice));
    END IF;
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_invoice_frozen BEFORE INSERT OR UPDATE OR DELETE ON invoices
    FOR EACH ROW EXECUTE FUNCTION trg_invoice_frozen();
CREATE TRIGGER trg_invoice_items_frozen BEFORE INSERT OR UPDATE OR DELETE ON invoice_items
    FOR EACH ROW EXECUTE FUNCTION trg_invoice_items_frozen();

-- Refuses any change or delete on tables that only ever grow: entry logs, change history and token entries.
CREATE FUNCTION trg_append_only() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM raise_rule('append_only', format('rows of %s are never changed or deleted', TG_TABLE_NAME));
    RETURN NULL;
END $$;

-- Refuses deleting memberships, membership roles and settings; they are ended or changed instead.
CREATE FUNCTION trg_no_delete() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM raise_rule('no_delete', format('rows of %s are never deleted', TG_TABLE_NAME));
    RETURN NULL;
END $$;

CREATE TRIGGER trg_append_only BEFORE UPDATE OR DELETE ON entry_logs
    FOR EACH ROW EXECUTE FUNCTION trg_append_only();
CREATE TRIGGER trg_append_only BEFORE UPDATE OR DELETE ON change_history_entries
    FOR EACH ROW EXECUTE FUNCTION trg_append_only();
CREATE TRIGGER trg_append_only BEFORE UPDATE OR DELETE ON token_balance_entries
    FOR EACH ROW EXECUTE FUNCTION trg_append_only();
CREATE TRIGGER trg_no_delete BEFORE DELETE ON memberships
    FOR EACH ROW EXECUTE FUNCTION trg_no_delete();
CREATE TRIGGER trg_no_delete BEFORE DELETE ON membership_roles
    FOR EACH ROW EXECUTE FUNCTION trg_no_delete();
CREATE TRIGGER trg_no_delete BEFORE DELETE ON settings
    FOR EACH ROW EXECUTE FUNCTION trg_no_delete();

-- Puts a periodic reservation back to active once its last unpaid repeat is paid.
CREATE FUNCTION trg_overdue_cleared() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF OLD.status = 'unpaid' AND NEW.status = 'confirmed' AND NEW.id_periodic_reservation IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM single_reservations
           WHERE id_periodic_reservation = NEW.id_periodic_reservation
                       AND status = 'unpaid') THEN
        UPDATE periodic_reservations SET status = 'active'
        WHERE id_periodic_reservation = NEW.id_periodic_reservation AND status = 'payment_overdue';
    END IF;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_overdue_cleared AFTER UPDATE OF status ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_overdue_cleared();

-- Records when a periodic reservation's status last changed; the grace period counts from there.
CREATE FUNCTION trg_status_changed_at() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'INSERT' OR NEW.status IS DISTINCT FROM OLD.status THEN
        NEW.status_changed_at := now();
    ELSE
        NEW.status_changed_at := OLD.status_changed_at;
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_status_changed_at BEFORE INSERT OR UPDATE ON periodic_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_status_changed_at();

-- Lets an unpaid future repeat expire only after its periodic reservation has been overdue for the whole
-- grace period.
CREATE FUNCTION trg_repeat_expiry() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NEW.status = 'expired' AND OLD.status IS DISTINCT FROM 'expired' AND NEW.starts_at > now()
        AND NOT EXISTS (
        SELECT 1 FROM periodic_reservations
        WHERE id_periodic_reservation = NEW.id_periodic_reservation
          AND (status = 'ended'
               OR (status = 'payment_overdue' AND status_changed_at <= now() - setting('repeat_grace')))) THEN
        PERFORM raise_rule('repeat_expiry',
            format('single %s can expire only after its periodic reservation is %s overdue',
                   NEW.id_single_reservation, setting('repeat_grace')));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_repeat_expiry BEFORE UPDATE OF status ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_repeat_expiry();

-- When an overdue repeat expires, ends its periodic reservation and expires its other unpaid repeats.
CREATE FUNCTION trg_expiry_ends_periodic() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NOT (OLD.status = 'unpaid' AND NEW.status = 'expired') THEN
        RETURN NULL;
    END IF;
    UPDATE periodic_reservations p
    SET status = 'ended',
        ends_on = greatest((now() AT TIME ZONE space_time_zone(p.id_space))::date, p.starts_on)
    WHERE p.id_periodic_reservation = NEW.id_periodic_reservation AND p.status = 'payment_overdue';
    IF FOUND THEN
        UPDATE single_reservations SET status = 'expired'
        WHERE id_periodic_reservation = NEW.id_periodic_reservation AND status = 'unpaid';
    END IF;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_expiry_ends_periodic AFTER UPDATE OF status ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_expiry_ends_periodic();

-- Writes every insert, update and delete of the tracked tables to the change history, with the old and new
-- values and who did it.
CREATE FUNCTION trg_change_history() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_old jsonb := CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END;
    v_new jsonb := CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END;
    v_row jsonb := coalesce(v_new, v_old);
    v_key jsonb := '{}';
    v_column text;
BEGIN
    FOREACH v_column IN ARRAY TG_ARGV LOOP
        v_key := v_key || jsonb_build_object(v_column, v_row -> v_column);
    END LOOP;
    INSERT INTO change_history_entries (id_user_account, id_staff_member,
                                        changed_table, changed_record_key,
                                        old_value, new_value)
    VALUES (nullif(current_setting('app.id_user_account', true), '')::bigint,
            nullif(current_setting('app.id_staff_member', true), '')::bigint,
            TG_TABLE_NAME, v_key, v_old::text, v_new::text);
    RETURN NULL;
END $$;

CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON user_accounts
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_user_account');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON companies
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_company');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON memberships
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_membership');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON membership_roles
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_membership_role');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON group_memberships
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_group_membership');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON invitations
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_invitation');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON requests
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_request');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_single_reservation');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON periodic_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_periodic_reservation');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON subscriptions
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_subscription');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON payments
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_payment');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON staff_members
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_staff_member');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON staff_role_assignments
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_staff_role_assignment');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON buildings
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_building');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON floors
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_floor');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON rooms
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_room');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON spaces
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_space');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON space_types
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_space_type');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON opening_hours
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_opening_hour');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON closed_days
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_building', 'closed_on');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON out_of_order_periods
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_out_of_order_period');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON currencies
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_currency');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON tiers
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_tier');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON tier_prices
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_tier_price');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON token_prices
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_token_price');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON tier_allowances
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_tier_allowance');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON space_token_costs
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_space', 'valid_from');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON staff_roles
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_staff_role');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON staff_role_permissions
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_staff_role', 'id_staff_permission');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON company_roles
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_company_role');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON company_role_permissions
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_company_role', 'id_company_permission');

-- Works out a single's token cost from the space's rate and keeps the cost and its split unchanged unless
-- the time changes.
CREATE FUNCTION trg_single_cost() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_rate integer;
BEGIN
    IF TG_OP = 'UPDATE' AND (NEW.starts_at, NEW.ends_at) IS NOT DISTINCT FROM (OLD.starts_at,
        OLD.ends_at) THEN
        IF NEW.token_cost IS DISTINCT FROM OLD.token_cost
           OR ((NEW.allowance_part, NEW.bought_part) IS DISTINCT FROM (OLD.allowance_part, OLD.bought_part)
               AND NOT (OLD.status = 'unpaid' AND NEW.status = 'confirmed')) THEN
            PERFORM raise_rule('single_cost_kept', 'the cost of a single changes only with its time');
        END IF;
        RETURN NEW;
    END IF;
    v_rate := space_token_cost(NEW.id_space, current_date);
    IF v_rate IS NULL THEN
        PERFORM raise_rule('single_cost', format('space %s has no token cost', NEW.id_space));
    END IF;
    IF NEW.token_cost <> token_cost(NEW.id_space, NEW.starts_at, NEW.ends_at) THEN
        PERFORM raise_rule('single_cost', format('a single costs %s tokens per minute of space %s',
            v_rate, NEW.id_space));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_single_cost BEFORE INSERT OR UPDATE OF starts_at, ends_at, token_cost, allowance_part,
    bought_part ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_single_cost();

-- At commit, checks every touched single has spent exactly the tokens its status requires.
CREATE FUNCTION trg_single_tokens_paid() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_TABLE_NAME = 'single_reservations' THEN
        PERFORM check_single_tokens(NEW.id_single_reservation);
    ELSIF NEW.id_single_reservation IS NOT NULL THEN
        PERFORM check_single_tokens(NEW.id_single_reservation);
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER single_tokens_paid AFTER INSERT OR UPDATE OF status,
    bought_part ON single_reservations
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_single_tokens_paid();
CREATE CONSTRAINT TRIGGER single_tokens_paid AFTER INSERT ON token_balance_entries
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_single_tokens_paid();

-- Lets a single become completed only after it has ended.
CREATE FUNCTION trg_single_finished() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NEW.status = 'completed' AND NEW.status IS DISTINCT FROM OLD.status
       AND NEW.ends_at > now() THEN
        PERFORM raise_rule('single_finished', format('single %s ends at %s, so it isn''t finished yet',
            NEW.id_single_reservation, NEW.ends_at));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_single_finished BEFORE UPDATE OF status ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_single_finished();

-- Keeps a subscription's start, client, tier and currency unchanged, and makes sure its payment method
-- belongs to the same client.
CREATE FUNCTION trg_subscription_kept() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'UPDATE' AND (NEW.starts_at, NEW.id_client, NEW.id_tier, NEW.id_currency, NEW.period_length)
       IS DISTINCT FROM (OLD.starts_at, OLD.id_client, OLD.id_tier, OLD.id_currency, OLD.period_length) THEN
        PERFORM raise_rule('subscription_kept',
            'only the end, its reason and the payment method of a subscription change');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM payment_methods
                   WHERE id_payment_method = NEW.id_payment_method AND id_client = NEW.id_client) THEN
        PERFORM raise_rule('own_payment_method',
            'a subscription is paid with a payment method of its own client');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_subscription_kept BEFORE INSERT OR UPDATE ON subscriptions
    FOR EACH ROW EXECUTE FUNCTION trg_subscription_kept();

-- Sets a door access token to expire after the access token lifetime and lets it only be revoked, once.
CREATE FUNCTION trg_access_token_lifetime() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.expires_at <> NEW.issued_at + setting('access_token_lifetime') THEN
            PERFORM raise_rule('access_token_lifetime',
                format('an access token is valid for %s after it is issued',
                setting('access_token_lifetime')));
        END IF;
    ELSIF (NEW.id_staff_member, NEW.id_user_account, NEW.token_hash, NEW.issued_at, NEW.expires_at)
          IS DISTINCT FROM (OLD.id_staff_member, OLD.id_user_account, OLD.token_hash, OLD.issued_at,
              OLD.expires_at)
          OR (OLD.revoked_at IS NOT NULL AND NEW.revoked_at IS DISTINCT FROM OLD.revoked_at) THEN
        PERFORM raise_rule('access_token_lifetime', 'an access token only gets revoked, once');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_access_token_lifetime BEFORE INSERT OR UPDATE ON access_tokens
    FOR EACH ROW EXECUTE FUNCTION trg_access_token_lifetime();

-- Sets a one-time code's expiry from its purpose (verification or password reset) and lets it be used only
-- once.
CREATE FUNCTION trg_code_lifetime() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_lifetime interval;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_lifetime := setting(CASE NEW.purpose WHEN 'email_verification' THEN 'verification_code_lifetime'
                                               ELSE 'reset_code_lifetime' END);
        IF NEW.expires_at <> NEW.sent_at + v_lifetime THEN
            PERFORM raise_rule('code_lifetime', format('a %s code lasts %s', NEW.purpose, v_lifetime));
        END IF;
    ELSIF (NEW.id_user_account, NEW.purpose, NEW.code_hash, NEW.sent_at, NEW.expires_at)
          IS DISTINCT FROM (OLD.id_user_account, OLD.purpose, OLD.code_hash, OLD.sent_at, OLD.expires_at)
          OR (OLD.used_at IS NOT NULL AND NEW.used_at IS DISTINCT FROM OLD.used_at)
          OR NEW.failed_attempts < OLD.failed_attempts THEN
        PERFORM raise_rule('code_lifetime',
            'a one-time code only gets used, once, and its failed tries only grow');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_code_lifetime BEFORE INSERT OR UPDATE ON one_time_codes
    FOR EACH ROW EXECUTE FUNCTION trg_code_lifetime();

-- Makes sure a group member is a current member of the group's company.
CREATE FUNCTION trg_group_member_in_company() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM user_groups g JOIN memberships m ON m.id_company = g.id_company
                   WHERE g.id_user_group = NEW.id_user_group AND m.id_user_account = NEW.id_user_account
                     AND m.joined_on <= NEW.starts_on
                         AND (m.removed_on IS NULL OR m.removed_on > NEW.starts_on)) THEN
        PERFORM raise_rule('group_member_in_company',
            'a group member is a current member of the group''s company');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_group_member_in_company BEFORE INSERT OR UPDATE OF id_user_group, id_user_account,
    starts_on
    ON group_memberships
    FOR EACH ROW EXECUTE FUNCTION trg_group_member_in_company();

-- Refuses inviting someone who is already a current member of the company.
CREATE FUNCTION trg_invitation_not_member() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM memberships m JOIN user_accounts u ON u.id_user_account = m.id_user_account
               WHERE m.id_company = NEW.id_company AND membership_current(m.id_membership, current_date)
                 AND u.id_user_account = NEW.id_recipient_user_account) THEN
        PERFORM raise_rule('invitation_not_member', 'an existing member of the company can''t be invited');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_invitation_not_member BEFORE INSERT ON invitations
    FOR EACH ROW EXECUTE FUNCTION trg_invitation_not_member();

-- Lets a setting change only its value and description, never its code.
CREATE FUNCTION trg_setting_kept() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NEW.code IS DISTINCT FROM OLD.code THEN
        PERFORM raise_rule('setting_kept', 'only the value and description of a setting change');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_setting_kept BEFORE UPDATE ON settings
    FOR EACH ROW EXECUTE FUNCTION trg_setting_kept();
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE OR DELETE ON settings
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('code');

-- Gives the system admin role every staff permission, including any permission added later.
CREATE FUNCTION trg_admin_gets_permission() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF TG_TABLE_NAME = 'staff_permissions' THEN
        INSERT INTO staff_role_permissions (id_staff_role, id_staff_permission)
        SELECT system_admin_role(), NEW.id_staff_permission WHERE system_admin_role() IS NOT NULL
        ON CONFLICT DO NOTHING;
    ELSE
        INSERT INTO staff_role_permissions (id_staff_role, id_staff_permission)
        SELECT NEW.id_staff_role, id_staff_permission FROM staff_permissions
        ON CONFLICT DO NOTHING;
    END IF;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_admin_gets_permission AFTER INSERT ON staff_permissions
    FOR EACH ROW EXECUTE FUNCTION trg_admin_gets_permission();
CREATE TRIGGER trg_admin_gets_permission AFTER INSERT OR UPDATE OF name ON staff_roles
    FOR EACH ROW WHEN (NEW.name = 'system admin') EXECUTE FUNCTION trg_admin_gets_permission();

-- At commit, refuses taking any staff permission away from the system admin role.
CREATE FUNCTION trg_admin_keeps_permissions() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF OLD.id_staff_role = system_admin_role()
       AND EXISTS (SELECT 1 FROM staff_permissions WHERE id_staff_permission = OLD.id_staff_permission)
       AND NOT EXISTS (SELECT 1 FROM staff_role_permissions
                       WHERE id_staff_role = OLD.id_staff_role
                           AND id_staff_permission = OLD.id_staff_permission) THEN
        PERFORM raise_rule('admin_has_every_permission',
            format('the system admin role keeps permission %s', OLD.id_staff_permission));
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER admin_keeps_permissions AFTER UPDATE OR DELETE ON staff_role_permissions
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_admin_keeps_permissions();

-- At commit, makes sure repeats are still created further ahead than the grace period, so an unpaid repeat
-- expires before it starts.
CREATE FUNCTION trg_lead_longer_than_grace() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF (SELECT value FROM settings WHERE code = 'repeat_lead_time')
       <= (SELECT value FROM settings WHERE code = 'repeat_grace') THEN
        PERFORM raise_rule('lead_longer_than_grace', 'repeat_lead_time must be longer than repeat_grace');
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER lead_longer_than_grace AFTER INSERT OR UPDATE ON settings
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
    WHEN (NEW.code IN ('repeat_lead_time', 'repeat_grace')) EXECUTE FUNCTION trg_lead_longer_than_grace();

COMMIT;
