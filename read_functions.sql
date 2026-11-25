BEGIN TRANSACTION;

CREATE FUNCTION viewed_client(p_id_user_account bigint, p_id_company bigint) RETURNS bigint
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public AS $$
BEGIN
    IF p_id_company IS NULL THEN
        RETURN user_client(p_id_user_account);
    END IF;
    IF current_membership(p_id_user_account, p_id_company) IS NULL THEN
        PERFORM raise_rule('current_member', 'only a current member sees the company');
    END IF;
    RETURN (SELECT id_client FROM companies WHERE id_company = p_id_company);
END $$;

CREATE FUNCTION my_reservations(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (id_single_reservation bigint, id_periodic_reservation bigint, id_space bigint, space_name text,
               starts_at timestamptz, ends_at timestamptz, status text, token_cost integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    v_client bigint := viewed_client(start_user_session(p_token), p_id_company);
BEGIN
    RETURN QUERY
    SELECT s.id_single_reservation, s.id_periodic_reservation, s.id_space, sp.name::text, s.starts_at, s.ends_at,
           s.status::text, s.token_cost
    FROM single_reservations s JOIN reservations r ON r.id_reservation = s.id_reservation
    JOIN spaces sp ON sp.id_space = s.id_space
    WHERE r.id_client = v_client
    ORDER BY s.starts_at DESC, s.id_single_reservation;
END $$;

CREATE FUNCTION my_balance(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (token_balance integer, tier text, allowance_left integer, period_ends_at timestamptz,
               subscription_ends_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company, 'balance.view');
BEGIN
    RETURN QUERY
    SELECT c.token_balance, t.name::text, allowance_available(c.id_client, now()), p.starts_at + sub.period_length,
           sub.ends_at
    FROM clients c
    LEFT JOIN subscriptions sub ON sub.id_client = c.id_client AND sub.starts_at <= now()
                                 AND (sub.ends_at IS NULL OR sub.ends_at > now())
    LEFT JOIN tiers t ON t.id_tier = sub.id_tier
    LEFT JOIN subscription_periods p ON p.id_subscription_period = period_at(c.id_client, now())
    WHERE c.id_client = v_client;
END $$;

CREATE FUNCTION company_members(p_token text, p_id_company bigint)
RETURNS TABLE (id_membership bigint, id_user_account bigint, username text, full_name text, role text,
               joined_on date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
    PERFORM viewed_client(start_user_session(p_token), p_id_company);
    RETURN QUERY
    SELECT m.id_membership, u.id_user_account, u.username::text, u.full_name::text, r.name::text, m.joined_on
    FROM memberships m JOIN user_accounts u ON u.id_user_account = m.id_user_account
    JOIN company_roles r ON r.id_company_role = membership_role_at(m.id_membership, now())
    WHERE m.id_company = p_id_company AND membership_current(m.id_membership, current_date)
    ORDER BY u.username;
END $$;

CREATE FUNCTION find_free_spaces(p_token text, p_id_building bigint, p_starts_at timestamptz, p_ends_at timestamptz)
RETURNS TABLE (id_space bigint, space_name text, space_type text, capacity integer, token_cost integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
    PERFORM start_user_session(p_token);
    RETURN QUERY
    SELECT s.id_space, s.name::text, t.name::text, s.capacity, token_cost(s.id_space, p_starts_at, p_ends_at)
    FROM free_spaces(p_id_building, p_starts_at, p_ends_at) f(id)
    JOIN spaces s ON s.id_space = f.id JOIN space_types t ON t.id_space_type = s.id_space_type
    ORDER BY s.id_space;
END $$;

CREATE FUNCTION unpaid_payments_of(p_id_client bigint)
RETURNS TABLE (id_payment bigint, amount numeric, id_currency character(3), due_on date, pays_for text)
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT p.id_payment, p.amount, p.id_currency, p.due_on,
           CASE WHEN p.id_token_purchase IS NOT NULL THEN 'token purchase' ELSE 'subscription period' END
    FROM payments p
    WHERE p.status = 'pending' AND p.due_on < current_date AND payment_client(p.id_payment) = p_id_client
    ORDER BY p.due_on, p.id_payment;
$$;

CREATE FUNCTION my_unpaid_payments(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (id_payment bigint, amount numeric, id_currency character(3), due_on date, pays_for text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
    RETURN QUERY SELECT * FROM unpaid_payments_of(acting_client(start_user_session(p_token), p_id_company,
                                                               'balance.view'));
END $$;

CREATE FUNCTION client_unpaid_payments(p_token text, p_id_client bigint)
RETURNS TABLE (id_payment bigint, amount numeric, id_currency character(3), due_on date, pays_for text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'invoice.issue');
    RETURN QUERY SELECT * FROM unpaid_payments_of(p_id_client);
END $$;

COMMIT;
