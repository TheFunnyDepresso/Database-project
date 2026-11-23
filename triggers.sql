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
    v_day date;
BEGIN
    IF v_role IS NULL THEN
        RETURN;
    END IF;
    PERFORM 1 FROM staff_roles WHERE id_staff_role = v_role FOR UPDATE;
    FOR v_day IN
        SELECT current_date
        UNION SELECT a.starts_on FROM staff_role_assignments a
              WHERE a.id_staff_role = v_role AND a.starts_on > current_date
        UNION SELECT a.ends_on + 1 FROM staff_role_assignments a
              WHERE a.id_staff_role = v_role AND a.ends_on >= current_date
        UNION SELECT s.employed_from FROM staff_members s
              JOIN staff_role_assignments a ON a.id_staff_member = s.id_staff_member
              WHERE a.id_staff_role = v_role AND s.employed_from > current_date
        UNION SELECT s.employed_until + 1 FROM staff_members s
              JOIN staff_role_assignments a ON a.id_staff_member = s.id_staff_member
              WHERE a.id_staff_role = v_role AND s.employed_until >= current_date
    LOOP
        IF NOT EXISTS (
            SELECT 1 FROM staff_role_assignments a
            JOIN staff_members s ON s.id_staff_member = a.id_staff_member
            WHERE a.id_staff_role = v_role
              AND a.starts_on <= v_day AND (a.ends_on IS NULL OR a.ends_on >= v_day)
              AND s.employed_from <= v_day AND (s.employed_until IS NULL OR s.employed_until >= v_day)
        ) THEN
            PERFORM raise_rule('one_system_admin', format('no system admin on %s', v_day));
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
    AFTER UPDATE OF id_staff_role, id_staff_member, starts_on, ends_on OR DELETE ON staff_role_assignments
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
    IF NOT EXISTS (SELECT 1 FROM token_prices WHERE id_currency = p_id_currency) THEN
        PERFORM raise_rule('currency_has_prices', format('currency %s has no token price', p_id_currency));
    END IF;
    SELECT t.name INTO v_tier FROM tiers t
    WHERE (t.retired_on IS NULL OR t.retired_on > current_date)
      AND NOT EXISTS (SELECT 1 FROM tier_prices p WHERE p.id_tier = t.id_tier AND p.id_currency = p_id_currency)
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
      AND NOT EXISTS (SELECT 1 FROM tier_prices p WHERE p.id_tier = p_id_tier AND p.id_currency = c.id_currency)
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

CREATE CONSTRAINT TRIGGER currency_has_prices AFTER INSERT ON currencies
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_currency_has_prices();
CREATE CONSTRAINT TRIGGER currency_has_prices AFTER UPDATE OF id_currency OR DELETE ON token_prices
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_currency_has_prices();
CREATE CONSTRAINT TRIGGER currency_has_prices AFTER UPDATE OF id_currency, id_tier OR DELETE ON tier_prices
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_currency_has_prices();
CREATE CONSTRAINT TRIGGER tier_has_prices AFTER INSERT ON tiers
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_tier_has_prices();
CREATE CONSTRAINT TRIGGER tier_has_prices AFTER UPDATE OF id_currency, id_tier OR DELETE ON tier_prices
    DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION trg_tier_has_prices();

COMMIT;
