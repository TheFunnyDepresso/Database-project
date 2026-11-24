BEGIN TRANSACTION;

CREATE FUNCTION raise_rule(p_rule text, p_detail text) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION '%: %', p_rule, p_detail USING ERRCODE = 'integrity_constraint_violation';
END $$;

-- subtypes

CREATE FUNCTION check_client_subtype(p_id_client bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

CREATE FUNCTION trg_one_subtype_per_client() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
CREATE CONSTRAINT TRIGGER one_subtype_per_client AFTER INSERT OR UPDATE OF id_client OR DELETE ON user_accounts
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_client();
CREATE CONSTRAINT TRIGGER one_subtype_per_client AFTER INSERT OR UPDATE OF id_client OR DELETE ON companies
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_one_subtype_per_client();

CREATE FUNCTION check_reservation_subtype(p_id_reservation bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
            format('reservation %s has %s single and periodic rows, needs exactly 1', p_id_reservation, v_count));
    END IF;
END $$;

CREATE FUNCTION trg_one_subtype_per_reservation() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

CREATE FUNCTION check_request_subtype(p_id_request bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
            format('request %s has %s reservation and access requests, needs exactly 1', p_id_request, v_count));
    END IF;
END $$;

CREATE FUNCTION trg_one_subtype_per_request() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- invoices

CREATE FUNCTION check_invoice_items(p_id_invoice bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM invoices WHERE id_invoice = p_id_invoice)
       AND NOT EXISTS (SELECT 1 FROM invoice_items WHERE id_invoice = p_id_invoice) THEN
        PERFORM raise_rule('invoice_has_items', format('invoice %s has no items', p_id_invoice));
    END IF;
END $$;

CREATE FUNCTION trg_invoice_has_items() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- company owner

CREATE FUNCTION owner_role() RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT id_company_role FROM company_roles WHERE name = 'owner';
$$;

CREATE FUNCTION membership_has_owner_role(p_id_membership bigint) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT EXISTS (SELECT 1 FROM membership_roles
                   WHERE id_membership = p_id_membership AND id_company_role = owner_role());
$$;

CREATE FUNCTION check_company_owner(p_id_company bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

CREATE FUNCTION trg_owner_from_company() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    PERFORM check_company_owner(NEW.id_company);
    RETURN NULL;
END $$;

CREATE FUNCTION trg_owner_from_membership() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

CREATE FUNCTION trg_owner_from_membership_role() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
        PERFORM check_company_owner(m.id_company) FROM memberships m WHERE m.id_membership = OLD.id_membership;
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

-- system admin

CREATE FUNCTION system_admin_role() RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT id_staff_role FROM staff_roles WHERE name = 'system admin';
$$;

CREATE FUNCTION check_system_admin() RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

CREATE FUNCTION trg_system_admin_from_role() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    PERFORM check_system_admin();
    RETURN NULL;
END $$;

CREATE FUNCTION trg_system_admin_from_assignment() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF OLD.id_staff_role = system_admin_role()
       OR (TG_OP = 'UPDATE' AND NEW.id_staff_role = system_admin_role()) THEN
        PERFORM check_system_admin();
    END IF;
    RETURN NULL;
END $$;

CREATE FUNCTION trg_system_admin_from_staff_member() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- currency and tier prices

CREATE FUNCTION check_currency_prices(p_id_currency character(3)) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
      AND NOT EXISTS (SELECT 1 FROM tier_prices p WHERE p.id_tier = t.id_tier AND p.id_currency = p_id_currency
                      AND p.valid_from <= current_date)
    LIMIT 1;
    IF FOUND THEN
        PERFORM raise_rule('currency_has_prices',
            format('currency %s has no price for tier %s', p_id_currency, v_tier));
    END IF;
END $$;

CREATE FUNCTION check_tier_prices(p_id_tier bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    v_currency character(3);
BEGIN
    IF NOT EXISTS (SELECT 1 FROM tiers WHERE id_tier = p_id_tier
                   AND (retired_on IS NULL OR retired_on > current_date)) THEN
        RETURN;
    END IF;
    SELECT c.id_currency INTO v_currency FROM currencies c
    WHERE (c.retired_on IS NULL OR c.retired_on > current_date)
      AND NOT EXISTS (SELECT 1 FROM tier_prices p WHERE p.id_tier = p_id_tier AND p.id_currency = c.id_currency
                      AND p.valid_from <= current_date)
    LIMIT 1;
    IF FOUND THEN
        PERFORM raise_rule('tier_has_prices', format('tier %s has no price in %s', p_id_tier, v_currency));
    END IF;
END $$;

CREATE FUNCTION trg_currency_has_prices() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF TG_TABLE_NAME = 'currencies' THEN
        PERFORM check_currency_prices(NEW.id_currency);
    ELSE
        PERFORM check_currency_prices(OLD.id_currency);
    END IF;
    RETURN NULL;
END $$;

CREATE FUNCTION trg_tier_has_prices() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- helpers

CREATE FUNCTION space_time_zone(p_id_space bigint) RETURNS text
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT b.time_zone FROM spaces s
    JOIN rooms r ON r.id_room = s.id_room
    JOIN floors f ON f.id_floor = r.id_floor
    JOIN buildings b ON b.id_building = f.id_building
    WHERE s.id_space = p_id_space;
$$;

CREATE FUNCTION reservation_space(p_id_reservation bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT coalesce((SELECT id_space FROM single_reservations WHERE id_reservation = p_id_reservation),
                    (SELECT id_space FROM periodic_reservations WHERE id_reservation = p_id_reservation));
$$;

CREATE FUNCTION space_retired_on(p_id_space bigint) RETURNS date
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT least(s.retired_on, r.retired_on, f.retired_on, b.retired_on)
    FROM spaces s JOIN rooms r ON r.id_room = s.id_room JOIN floors f ON f.id_floor = r.id_floor
    JOIN buildings b ON b.id_building = f.id_building
    WHERE s.id_space = p_id_space;
$$;

CREATE FUNCTION space_token_cost(p_id_space bigint, p_on date) RETURNS integer
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT tokens_per_minute FROM space_token_costs
    WHERE id_space = p_id_space AND valid_from <= p_on
    ORDER BY valid_from DESC LIMIT 1;
$$;

CREATE FUNCTION space_building(p_id_space bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT f.id_building FROM spaces s
    JOIN rooms r ON r.id_room = s.id_room
    JOIN floors f ON f.id_floor = r.id_floor
    WHERE s.id_space = p_id_space;
$$;

CREATE FUNCTION client_company(p_id_client bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT id_company FROM companies WHERE id_client = p_id_client;
$$;

CREATE FUNCTION membership_current(p_id_membership bigint, p_on date) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT EXISTS (SELECT 1 FROM memberships WHERE id_membership = p_id_membership
                   AND joined_on <= p_on AND (removed_on IS NULL OR removed_on > p_on));
$$;

CREATE FUNCTION membership_role_at(p_id_membership bigint, p_at timestamptz) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT id_company_role FROM membership_roles
    WHERE id_membership = p_id_membership AND effective_at <= p_at
    ORDER BY effective_at DESC LIMIT 1;
$$;

CREATE FUNCTION company_role_has_permission(p_id_company_role bigint, p_code text) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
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

-- 1 subscriptions start now

CREATE FUNCTION on_period_grid(p_subscription_start timestamptz, p_at timestamptz) RETURNS boolean
LANGUAGE sql IMMUTABLE SET search_path = pg_catalog, public AS $$
    SELECT p_at >= p_subscription_start
       AND mod(extract(epoch FROM p_at - p_subscription_start), 2592000) = 0;
$$;

CREATE FUNCTION trg_subscription_start() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF NEW.starts_at <> now() THEN
        PERFORM raise_rule('subscription_starts_now',
            format('a subscription should start now, not at %s', NEW.starts_at));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_subscription_start BEFORE INSERT ON subscriptions
    FOR EACH ROW EXECUTE FUNCTION trg_subscription_start();

-- 2 periods on the 30-day grid

CREATE FUNCTION trg_period_grid() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    v_sub subscriptions%ROWTYPE;
    v_pay payments%ROWTYPE;
BEGIN
    SELECT * INTO v_sub FROM subscriptions WHERE id_subscription = NEW.id_subscription;
    SELECT * INTO v_pay FROM payments WHERE id_payment = NEW.id_payment;
    IF NOT on_period_grid(v_sub.starts_at, NEW.starts_at) THEN
        PERFORM raise_rule('period_on_grid',
            format('period %s is not on the 30-day grid of subscription %s', NEW.starts_at, NEW.id_subscription));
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

-- 4 time zones

CREATE FUNCTION trg_check_time_zone() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- 5 no role cycles

CREATE FUNCTION trg_no_company_role_cycle() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

CREATE FUNCTION trg_no_staff_role_cycle() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF NEW.id_inherits_from_staff_role IS NOT NULL AND EXISTS (
        WITH RECURSIVE up AS (
            SELECT NEW.id_inherits_from_staff_role AS id
            UNION
            SELECT r.id_inherits_from_staff_role FROM staff_roles r JOIN up ON r.id_staff_role = up.id
            WHERE r.id_inherits_from_staff_role IS NOT NULL
        ) SELECT 1 FROM up WHERE id = NEW.id_staff_role) THEN
        PERFORM raise_rule('no_role_cycle', format('staff role %s would inherit from itself', NEW.id_staff_role));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_no_role_cycle BEFORE INSERT OR UPDATE OF id_inherits_from_company_role ON company_roles
    FOR EACH ROW EXECUTE FUNCTION trg_no_company_role_cycle();
CREATE TRIGGER trg_no_role_cycle BEFORE INSERT OR UPDATE OF id_inherits_from_staff_role ON staff_roles
    FOR EACH ROW EXECUTE FUNCTION trg_no_staff_role_cycle();

-- 6 status transitions

CREATE FUNCTION trg_status_transition() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
            v_moves := '{confirmed>cancelled,confirmed>completed,confirmed>no_show,unpaid>confirmed,unpaid>cancelled,unpaid>expired}';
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

-- 7 booking path

CREATE FUNCTION trg_booking_path() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
        PERFORM raise_rule('booking_path', 'a company booking needs exactly one of a request or a membership');
    END IF;
    IF NEW.id_reservation_request IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM reservation_requests rr JOIN requests q ON q.id_request = rr.id_request
        WHERE rr.id_reservation_request = NEW.id_reservation_request
          AND q.status = 'granted' AND q.id_receiver_company = v_company) THEN
        PERFORM raise_rule('booking_path', 'the reservation request is not granted for this company');
    END IF;
    IF NEW.id_made_by_membership IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM memberships m WHERE m.id_membership = NEW.id_made_by_membership
          AND m.id_company = v_company AND membership_current(m.id_membership, NEW.created_at::date)) THEN
        PERFORM raise_rule('booking_path', 'the membership is not a current member of this company');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_booking_path BEFORE INSERT ON reservations
    FOR EACH ROW EXECUTE FUNCTION trg_booking_path();

-- 8 repeats match their periodic reservation

CREATE FUNCTION trg_repeat_match() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
        PERFORM raise_rule('repeat_match', 'a repeat falls on a weekday, time and date of its periodic reservation');
    END IF;
    IF EXISTS (SELECT 1 FROM periodic_reservations
               WHERE id_periodic_reservation = NEW.id_periodic_reservation AND status = 'ended') THEN
        PERFORM raise_rule('repeat_match', 'an ended periodic reservation creates no repeats');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_repeat_match BEFORE INSERT OR UPDATE OF starts_at, ends_at, id_periodic_reservation ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_repeat_match();

CREATE FUNCTION trg_request_space() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- 9 grant source

CREATE FUNCTION trg_grant_source() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    v_res reservations%ROWTYPE;
    v_company bigint;
BEGIN
    SELECT * INTO v_res FROM reservations WHERE id_reservation = NEW.id_reservation;
    v_company := client_company(v_res.id_client);
    IF v_company IS NULL THEN
        IF NEW.id_access_request IS NOT NULL OR NEW.id_given_by_membership IS NOT NULL
            OR NEW.id_user_group IS NOT NULL THEN
            PERFORM raise_rule('grant_source', 'a grant on an individual reservation has no source and no group');
        END IF;
        RETURN NEW;
    END IF;
    IF num_nonnulls(NEW.id_access_request, NEW.id_given_by_membership) <> 1 THEN
        PERFORM raise_rule('grant_source', 'a company grant needs exactly one of an access request or a member');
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
        SELECT 1 FROM user_groups g WHERE g.id_user_group = NEW.id_user_group AND g.id_company = v_company) THEN
        PERFORM raise_rule('grant_source', 'the user group belongs to another company');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_grant_source BEFORE INSERT ON access_grants
    FOR EACH ROW EXECUTE FUNCTION trg_grant_source();

-- 10 booking check

CREATE FUNCTION check_single_booking(p_id_space bigint, p_starts_at timestamptz, p_ends_at timestamptz,
                                     p_id_single bigint, p_id_periodic bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    v_tz text := space_time_zone(p_id_space);
    v_building bigint := space_building(p_id_space);
    v_day date := (p_starts_at AT TIME ZONE v_tz)::date;
    v_from time := (p_starts_at AT TIME ZONE v_tz)::time;
    v_to time := (p_ends_at AT TIME ZONE v_tz)::time;
    v_hours opening_hours%ROWTYPE;
BEGIN
    PERFORM 1 FROM spaces WHERE id_space = p_id_space FOR UPDATE;
    IF p_starts_at < now() THEN
        PERFORM raise_rule('booking_in_future', 'a booking starts in the future');
    END IF;
    IF space_retired_on(p_id_space) <= v_day THEN
        PERFORM raise_rule('space_not_retired', format('space %s is retired by %s', p_id_space, v_day));
    END IF;
    IF ((p_ends_at - interval '1 second') AT TIME ZONE v_tz)::date <> v_day THEN
        PERFORM raise_rule('booking_within_hours', 'a booking can''t cross midnight');
    END IF;
    IF v_to = '00:00' THEN
        v_to := '24:00';
    END IF;
    SELECT * INTO v_hours FROM opening_hours
    WHERE id_building = v_building AND weekday = extract(isodow FROM v_day) AND valid_from <= v_day
    ORDER BY valid_from DESC LIMIT 1;
    IF NOT FOUND OR v_from < v_hours.opens_at OR v_to > v_hours.closes_at THEN
        PERFORM raise_rule('booking_within_hours', format('space %s is not open then on %s', p_id_space, v_day));
    END IF;
    IF EXISTS (SELECT 1 FROM closed_days WHERE id_building = v_building AND closed_on = v_day) THEN
        PERFORM raise_rule('booking_within_hours', format('the building is closed on %s', v_day));
    END IF;
    IF EXISTS (SELECT 1 FROM out_of_order_periods o WHERE o.id_space = p_id_space
               AND tstzrange(o.starts_at, o.ends_at) && tstzrange(p_starts_at, p_ends_at)) THEN
        PERFORM raise_rule('booking_not_out_of_order', format('space %s is out of order then', p_id_space));
    END IF;
    IF EXISTS (SELECT 1 FROM single_reservations s
               WHERE s.id_space = p_id_space AND s.status IN ('confirmed', 'unpaid')
                 AND s.id_single_reservation IS DISTINCT FROM p_id_single
                 AND tstzrange(s.starts_at, s.ends_at) && tstzrange(p_starts_at, p_ends_at)) THEN
        PERFORM raise_rule('no_booking_overlap', format('space %s is already booked then', p_id_space));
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
        PERFORM raise_rule('no_booking_overlap',
            format('space %s is held by a periodic reservation then', p_id_space));
    END IF;
END $$;

CREATE FUNCTION trg_booking_check_single() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF NEW.status IN ('confirmed', 'unpaid') THEN
        PERFORM check_single_booking(NEW.id_space, NEW.starts_at, NEW.ends_at,
            CASE WHEN TG_OP = 'UPDATE' THEN NEW.id_single_reservation END, NEW.id_periodic_reservation);
    END IF;
    RETURN NEW;
END $$;

CREATE FUNCTION trg_booking_check_periodic() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
                 AND daterange(p.starts_on, p.ends_on, '[]') && daterange(NEW.starts_on, NEW.ends_on, '[]')) THEN
        PERFORM raise_rule('no_booking_overlap',
            format('space %s already has a periodic reservation then', v_space));
    END IF;
    RETURN NEW;
END $$;

CREATE FUNCTION trg_booking_check_request() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
    BEFORE INSERT OR UPDATE OF start_time, end_time, weekday, starts_on, ends_on, status ON periodic_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_booking_check_periodic();
CREATE TRIGGER trg_booking_check BEFORE UPDATE OF status ON requests
    FOR EACH ROW EXECUTE FUNCTION trg_booking_check_request();

-- 11 out of order and closed days cancel clashing singles

CREATE FUNCTION trg_space_unavailable() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- 12 and 13 allowance and returns

CREATE FUNCTION period_at(p_id_client bigint, p_at timestamptz) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT p.id_subscription_period
    FROM subscriptions sub
    JOIN subscription_periods p ON p.id_subscription = sub.id_subscription
    WHERE sub.id_client = p_id_client
      AND sub.starts_at <= p_at AND (sub.ends_at IS NULL OR sub.ends_at > p_at)
      AND p.starts_at <= p_at AND p_at < p.starts_at + interval '720 hours';
$$;

CREATE FUNCTION booking_period(p_id_single bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT period_at(r.id_client, s.starts_at)
    FROM single_reservations s JOIN reservations r ON r.id_reservation = s.id_reservation
    WHERE s.id_single_reservation = p_id_single;
$$;

CREATE FUNCTION take_allowance(p_id_client bigint, p_at timestamptz, p_amount integer, p_id_single bigint)
RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

CREATE FUNCTION trg_allowance() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

CREATE FUNCTION trg_cancel_return() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    v_spent integer;
BEGIN
    IF NOT (NEW.status = 'cancelled' AND OLD.status = 'confirmed') THEN
        RETURN NULL;
    END IF;
    SELECT coalesce(sum(token_change), 0) INTO v_spent FROM token_balance_entries
    WHERE id_single_reservation = NEW.id_single_reservation;
    IF NEW.bought_part > 0 AND v_spent = -NEW.bought_part THEN
        INSERT INTO token_balance_entries (id_single_reservation, token_change)
        VALUES (NEW.id_single_reservation, NEW.bought_part);
    END IF;
    IF NEW.allowance_part > 0 THEN
        UPDATE subscription_periods SET allowance_left = allowance_left + NEW.allowance_part
        WHERE id_subscription_period = booking_period(NEW.id_single_reservation);
    END IF;
    RETURN NULL;
END $$;

CREATE TRIGGER trg_allowance AFTER INSERT OR UPDATE OF status, starts_at, allowance_part ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_allowance();
CREATE TRIGGER trg_cancel_return AFTER UPDATE OF status ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_cancel_return();

-- 3 payment results

CREATE FUNCTION trg_payment_result() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
        INSERT INTO subscription_periods (id_subscription, id_payment, starts_at, allowance_left, price_charged)
        VALUES (NEW.id_subscription, NEW.id_payment, NEW.period_starts_at,
                coalesce((SELECT tokens FROM tier_allowances WHERE id_tier = v_sub.id_tier
                          AND valid_from <= NEW.period_starts_at ORDER BY valid_from DESC LIMIT 1), 0),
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

-- 14 and 15 token entries and the balance

CREATE FUNCTION trg_token_entry_amount() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    v_single single_reservations%ROWTYPE;
    v_total integer;
BEGIN
    IF NEW.id_token_purchase IS NOT NULL THEN
        IF NEW.token_change <> (SELECT token_count
            FROM token_purchases WHERE id_token_purchase = NEW.id_token_purchase)
           OR NOT EXISTS (SELECT 1 FROM payments WHERE id_token_purchase = NEW.id_token_purchase
               AND status = 'paid') THEN
            PERFORM raise_rule('token_entry_amount', 'a purchase adds its token count once its payment is paid');
        END IF;
    ELSE
        SELECT * INTO v_single FROM single_reservations WHERE id_single_reservation = NEW.id_single_reservation;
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

CREATE FUNCTION trg_token_balance() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    UPDATE clients SET token_balance = token_balance + NEW.token_change
    WHERE id_client = coalesce(
        (SELECT id_client FROM token_purchases WHERE id_token_purchase = NEW.id_token_purchase),
        (SELECT r.id_client FROM single_reservations s JOIN reservations r ON r.id_reservation = s.id_reservation
         WHERE s.id_single_reservation = NEW.id_single_reservation));
    RETURN NULL;
END $$;

CREATE TRIGGER trg_token_entry_amount BEFORE INSERT ON token_balance_entries
    FOR EACH ROW EXECUTE FUNCTION trg_token_entry_amount();
CREATE TRIGGER trg_token_balance AFTER INSERT ON token_balance_entries
    FOR EACH ROW EXECUTE FUNCTION trg_token_balance();

-- 16 and 17 price snapshots

CREATE FUNCTION trg_price_snapshot() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
    SELECT price INTO v_price FROM token_prices
    WHERE id_currency = NEW.id_currency AND valid_from <= NEW.purchased_at::date
    ORDER BY valid_from DESC LIMIT 1;
    IF NOT FOUND THEN
        PERFORM raise_rule('price_snapshot', format('no token price is valid in %s', NEW.id_currency));
    END IF;
    NEW.unit_price := v_price;
    NEW.total := NEW.token_count * v_price;
    RETURN NEW;
END $$;

CREATE FUNCTION trg_period_snapshot_frozen() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- 18 and 19 payments

CREATE FUNCTION currency_retired(p_id_currency character(3), p_on date) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT EXISTS (SELECT 1 FROM currencies WHERE id_currency = p_id_currency
                   AND retired_on IS NOT NULL AND retired_on <= p_on);
$$;

CREATE FUNCTION trg_payment_matches_item() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    v_purchase token_purchases%ROWTYPE;
    v_sub subscriptions%ROWTYPE;
    v_price numeric(12,2);
BEGIN
    IF NEW.id_token_purchase IS NOT NULL THEN
        SELECT * INTO v_purchase FROM token_purchases WHERE id_token_purchase = NEW.id_token_purchase;
        IF NEW.amount <> v_purchase.total OR NEW.id_currency <> v_purchase.id_currency THEN
            PERFORM raise_rule('payment_matches_item', 'a token payment equals the purchase total and currency');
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
    IF NOT on_period_grid(v_sub.starts_at, NEW.period_starts_at) THEN
        PERFORM raise_rule('period_on_grid',
            format('%s is not a period start of the subscription', NEW.period_starts_at));
    END IF;
    IF currency_retired(NEW.id_currency, current_date) AND v_sub.starts_at >=
       (SELECT retired_on FROM currencies WHERE id_currency = NEW.id_currency) THEN
        PERFORM raise_rule('currency_not_retired', format('%s is retired', NEW.id_currency));
    END IF;
    SELECT price INTO v_price FROM tier_prices
    WHERE id_tier = v_sub.id_tier AND id_currency = v_sub.id_currency AND valid_from <= NEW.period_starts_at
    ORDER BY valid_from DESC LIMIT 1;
    IF v_price IS NULL OR NEW.amount <> v_price THEN
        PERFORM raise_rule('payment_matches_item', format('a period payment equals the tier price %s', v_price));
    END IF;
    RETURN NEW;
END $$;

CREATE FUNCTION trg_payment_update() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        PERFORM raise_rule('payment_kept', 'payments are never deleted');
    END IF;
    IF (NEW.amount, NEW.id_currency, NEW.id_token_purchase, NEW.id_subscription, NEW.period_starts_at, NEW.due_on)
       IS DISTINCT FROM (OLD.amount, OLD.id_currency,
           OLD.id_token_purchase, OLD.id_subscription, OLD.period_starts_at, OLD.due_on) THEN
        PERFORM raise_rule('payment_kept', 'only the status, payment date and provider number of a payment change');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_payment_matches_item BEFORE INSERT ON payments
    FOR EACH ROW EXECUTE FUNCTION trg_payment_matches_item();
CREATE TRIGGER trg_payment_update BEFORE UPDATE OR DELETE ON payments
    FOR EACH ROW EXECUTE FUNCTION trg_payment_update();

-- 20 and 21 prices and retired currencies

CREATE FUNCTION trg_prices_frozen() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF OLD.valid_from <= current_date OR (TG_OP = 'UPDATE' AND NEW.valid_from <= current_date) THEN
        PERFORM raise_rule('prices_frozen', 'a price can change only before it becomes valid');
    END IF;
    RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END $$;

CREATE FUNCTION trg_retired_currency() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF currency_retired(NEW.id_currency, current_date) THEN
        PERFORM raise_rule('currency_not_retired', format('%s is retired', NEW.id_currency));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_prices_frozen BEFORE UPDATE OR DELETE ON tier_prices
    FOR EACH ROW EXECUTE FUNCTION trg_prices_frozen();
CREATE TRIGGER trg_prices_frozen BEFORE UPDATE OR DELETE ON token_prices
    FOR EACH ROW EXECUTE FUNCTION trg_prices_frozen();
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

-- 22 invoices

CREATE FUNCTION payment_client(p_id_payment bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT coalesce(t.id_client, s.id_client) FROM payments p
    LEFT JOIN token_purchases t ON t.id_token_purchase = p.id_token_purchase
    LEFT JOIN subscriptions s ON s.id_subscription = p.id_subscription
    WHERE p.id_payment = p_id_payment;
$$;

CREATE FUNCTION trg_invoice_payments() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF payment_client(NEW.id_payment) <> (SELECT id_client FROM invoices WHERE id_invoice = NEW.id_invoice) THEN
        PERFORM raise_rule('invoice_payments', 'an invoice only holds payments of its own client');
    END IF;
    IF EXISTS (SELECT 1 FROM invoice_items i JOIN payments p ON p.id_payment = i.id_payment
               WHERE i.id_invoice = NEW.id_invoice AND i.id_invoice_item IS DISTINCT FROM NEW.id_invoice_item
                 AND p.id_currency <> (SELECT id_currency FROM payments WHERE id_payment = NEW.id_payment)) THEN
        PERFORM raise_rule('invoice_payments', 'all payments on an invoice are in one currency');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_invoice_payments BEFORE INSERT OR UPDATE ON invoice_items
    FOR EACH ROW EXECUTE FUNCTION trg_invoice_payments();

CREATE FUNCTION trg_invoice_frozen() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

CREATE FUNCTION trg_invoice_items_frozen() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- 23 and 24 rows that are kept

CREATE FUNCTION trg_append_only() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    PERFORM raise_rule('append_only', format('rows of %s are never changed or deleted', TG_TABLE_NAME));
    RETURN NULL;
END $$;

CREATE FUNCTION trg_no_delete() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- 25 overdue cleared

CREATE FUNCTION trg_overdue_cleared() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- 27 status change time

CREATE FUNCTION trg_status_changed_at() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- 28 unpaid repeats expire after the grace period

CREATE FUNCTION trg_repeat_expiry() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF NEW.status = 'expired' AND OLD.status IS DISTINCT FROM 'expired' AND NOT EXISTS (
        SELECT 1 FROM periodic_reservations
        WHERE id_periodic_reservation = NEW.id_periodic_reservation
          AND (status = 'ended'
               OR (status = 'payment_overdue' AND status_changed_at <= now() - interval '14 days'))) THEN
        PERFORM raise_rule('repeat_expiry',
            format('single %s can expire only after its periodic reservation is 14 days overdue',
                   NEW.id_single_reservation));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_repeat_expiry BEFORE UPDATE OF status ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_repeat_expiry();

CREATE FUNCTION trg_expiry_ends_periodic() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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

-- 26 change history

CREATE FUNCTION trg_change_history() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    v_new jsonb := to_jsonb(NEW);
    v_key jsonb := '{}';
    v_column text;
BEGIN
    FOREACH v_column IN ARRAY TG_ARGV LOOP
        v_key := v_key || jsonb_build_object(v_column, v_new -> v_column);
    END LOOP;
    INSERT INTO change_history_entries (id_user_account, id_staff_member, changed_table, changed_record_key,
                                        old_value, new_value)
    VALUES (nullif(current_setting('app.id_user_account', true), '')::bigint,
            nullif(current_setting('app.id_staff_member', true), '')::bigint,
            TG_TABLE_NAME, v_key,
            CASE WHEN TG_OP = 'UPDATE' THEN to_jsonb(OLD)::text END, v_new::text);
    RETURN NULL;
END $$;


CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON user_accounts
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_user_account');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON companies
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_company');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON memberships
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_membership');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON membership_roles
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_membership_role');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON group_memberships
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_group_membership');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON invitations
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_invitation');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON requests
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_request');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_single_reservation');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON periodic_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_periodic_reservation');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON subscriptions
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_subscription');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON payments
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_payment');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON staff_members
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_staff_member');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON staff_role_assignments
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_staff_role_assignment');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON buildings
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_building');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON floors
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_floor');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON rooms
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_room');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON spaces
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_space');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON space_types
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_space_type');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON opening_hours
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_opening_hour');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON closed_days
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_building', 'closed_on');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON out_of_order_periods
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_out_of_order_period');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON currencies
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_currency');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON tiers
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_tier');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON tier_prices
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_tier_price');
CREATE TRIGGER trg_change_history AFTER INSERT OR UPDATE ON token_prices
    FOR EACH ROW EXECUTE FUNCTION trg_change_history('id_token_price');

-- 29 rules from the 2026-11-24 review

CREATE FUNCTION trg_single_cost() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    v_rate integer;
BEGIN
    IF TG_OP = 'UPDATE' AND (NEW.starts_at, NEW.ends_at) IS NOT DISTINCT FROM (OLD.starts_at, OLD.ends_at) THEN
        IF (NEW.token_cost, NEW.allowance_part, NEW.bought_part)
           IS DISTINCT FROM (OLD.token_cost, OLD.allowance_part, OLD.bought_part) THEN
            PERFORM raise_rule('single_cost_kept', 'the cost of a single changes only with its time');
        END IF;
        RETURN NEW;
    END IF;
    v_rate := space_token_cost(NEW.id_space, current_date);
    IF v_rate IS NULL THEN
        PERFORM raise_rule('single_cost', format('space %s has no token cost', NEW.id_space));
    END IF;
    IF NEW.token_cost <> v_rate * extract(epoch FROM NEW.ends_at - NEW.starts_at)::integer / 60 THEN
        PERFORM raise_rule('single_cost', format('a single costs %s tokens per minute of space %s',
            v_rate, NEW.id_space));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_single_cost BEFORE INSERT OR UPDATE OF starts_at, ends_at, token_cost, allowance_part,
    bought_part ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_single_cost();

CREATE FUNCTION check_single_tokens(p_id_single bigint) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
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
    IF v_single.status IN ('confirmed', 'completed', 'no_show') AND v_spent <> v_single.bought_part THEN
        PERFORM raise_rule('single_tokens_paid', format('single %s has spent %s of its %s bought tokens',
            p_id_single, v_spent, v_single.bought_part));
    ELSIF v_single.status IN ('unpaid', 'cancelled', 'expired') AND v_spent <> 0 THEN
        PERFORM raise_rule('single_tokens_paid', format('single %s keeps %s tokens it should have returned',
            p_id_single, v_spent));
    END IF;
END $$;

CREATE FUNCTION trg_single_tokens_paid() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF TG_TABLE_NAME = 'single_reservations' THEN
        PERFORM check_single_tokens(NEW.id_single_reservation);
    ELSIF NEW.id_single_reservation IS NOT NULL THEN
        PERFORM check_single_tokens(NEW.id_single_reservation);
    END IF;
    RETURN NULL;
END $$;

CREATE CONSTRAINT TRIGGER single_tokens_paid AFTER INSERT OR UPDATE OF status, bought_part ON single_reservations
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_single_tokens_paid();
CREATE CONSTRAINT TRIGGER single_tokens_paid AFTER INSERT ON token_balance_entries
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_single_tokens_paid();

CREATE FUNCTION trg_single_finished() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF NEW.status IN ('completed', 'no_show') AND NEW.status IS DISTINCT FROM OLD.status
       AND NEW.ends_at > now() THEN
        PERFORM raise_rule('single_finished', format('single %s ends at %s, so it isn''t finished yet',
            NEW.id_single_reservation, NEW.ends_at));
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_single_finished BEFORE UPDATE OF status ON single_reservations
    FOR EACH ROW EXECUTE FUNCTION trg_single_finished();

CREATE FUNCTION trg_subscription_kept() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF TG_OP = 'UPDATE' AND (NEW.starts_at, NEW.id_client, NEW.id_tier, NEW.id_currency)
       IS DISTINCT FROM (OLD.starts_at, OLD.id_client, OLD.id_tier, OLD.id_currency) THEN
        PERFORM raise_rule('subscription_kept',
            'only the end, its reason and the payment method of a subscription change');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM payment_methods
                   WHERE id_payment_method = NEW.id_payment_method AND id_client = NEW.id_client) THEN
        PERFORM raise_rule('own_payment_method', 'a subscription is paid with a payment method of its own client');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_subscription_kept BEFORE INSERT OR UPDATE ON subscriptions
    FOR EACH ROW EXECUTE FUNCTION trg_subscription_kept();

CREATE FUNCTION trg_access_token_lifetime() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.expires_at <> NEW.issued_at + interval '20 minutes' THEN
            PERFORM raise_rule('access_token_lifetime', 'an access token is valid for 20 minutes after it is issued');
        END IF;
    ELSIF (NEW.id_staff_member, NEW.id_user_account, NEW.token_hash, NEW.issued_at, NEW.expires_at)
          IS DISTINCT FROM (OLD.id_staff_member, OLD.id_user_account, OLD.token_hash, OLD.issued_at, OLD.expires_at)
          OR (OLD.revoked_at IS NOT NULL AND NEW.revoked_at IS DISTINCT FROM OLD.revoked_at) THEN
        PERFORM raise_rule('access_token_lifetime', 'an access token only gets revoked, once');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_access_token_lifetime BEFORE INSERT OR UPDATE ON access_tokens
    FOR EACH ROW EXECUTE FUNCTION trg_access_token_lifetime();

CREATE FUNCTION trg_code_lifetime() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
DECLARE
    v_lifetime interval;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_lifetime := CASE NEW.purpose WHEN 'email_verification' THEN interval '24 hours'
                                       ELSE interval '30 minutes' END;
        IF NEW.expires_at <> NEW.sent_at + v_lifetime THEN
            PERFORM raise_rule('code_lifetime',
                'a verification code lasts 24 hours and a password reset code 30 minutes');
        END IF;
    ELSIF (NEW.id_user_account, NEW.purpose, NEW.code_hash, NEW.sent_at, NEW.expires_at)
          IS DISTINCT FROM (OLD.id_user_account, OLD.purpose, OLD.code_hash, OLD.sent_at, OLD.expires_at)
          OR (OLD.used_at IS NOT NULL AND NEW.used_at IS DISTINCT FROM OLD.used_at) THEN
        PERFORM raise_rule('code_lifetime', 'a one-time code only gets used, once');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_code_lifetime BEFORE INSERT OR UPDATE ON one_time_codes
    FOR EACH ROW EXECUTE FUNCTION trg_code_lifetime();

CREATE FUNCTION trg_group_member_in_company() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM user_groups g JOIN memberships m ON m.id_company = g.id_company
                   WHERE g.id_user_group = NEW.id_user_group AND m.id_user_account = NEW.id_user_account
                     AND m.joined_on <= NEW.starts_on AND (m.removed_on IS NULL OR m.removed_on > NEW.starts_on)) THEN
        PERFORM raise_rule('group_member_in_company', 'a group member is a current member of the group''s company');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_group_member_in_company BEFORE INSERT OR UPDATE OF id_user_group, id_user_account, starts_on
    ON group_memberships
    FOR EACH ROW EXECUTE FUNCTION trg_group_member_in_company();

CREATE FUNCTION trg_invitation_not_member() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog, public AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM memberships m JOIN user_accounts u ON u.id_user_account = m.id_user_account
               WHERE m.id_company = NEW.id_company AND membership_current(m.id_membership, current_date)
                 AND (lower(btrim(u.email)) = lower(btrim(NEW.invited_email))
                      OR u.id_user_account = NEW.id_recipient_user_account)) THEN
        PERFORM raise_rule('invitation_not_member', 'an existing member of the company can''t be invited');
    END IF;
    RETURN NEW;
END $$;

CREATE TRIGGER trg_invitation_not_member BEFORE INSERT ON invitations
    FOR EACH ROW EXECUTE FUNCTION trg_invitation_not_member();

COMMIT;
