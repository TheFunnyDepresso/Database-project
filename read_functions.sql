BEGIN TRANSACTION;

-- Returns the client whose data a user is looking at: their own, or a company they are a current member of.
CREATE FUNCTION viewed_client(p_id_user_account bigint, p_id_company bigint) RETURNS bigint
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF p_id_company IS NULL THEN
        RETURN user_client(p_id_user_account);
    END IF;
    IF current_membership(p_id_user_account, p_id_company) IS NULL THEN
        PERFORM raise_rule('current_member', 'only a current member sees the company');
    END IF;
    RETURN (SELECT id_client FROM companies WHERE id_company = p_id_company);
END $$;

-- Lists the singles of the user or of their company, newest first.
CREATE FUNCTION my_reservations(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (id_single_reservation bigint, id_reservation bigint, id_periodic_reservation bigint,
               id_space bigint, space_name text, starts_at timestamptz, ends_at timestamptz,
               status text, token_cost integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_client bigint := viewed_client(start_user_session(p_token), p_id_company);
BEGIN
    RETURN QUERY
    SELECT s.id_single_reservation, s.id_reservation, s.id_periodic_reservation, s.id_space,
           sp.name::text, s.starts_at, s.ends_at, s.status::text, s.token_cost
    FROM single_reservations s JOIN reservations r ON r.id_reservation = s.id_reservation
    JOIN spaces sp ON sp.id_space = s.id_space
    WHERE r.id_client = v_client
    ORDER BY s.starts_at DESC, s.id_single_reservation;
END $$;

-- Shows a client's token balance, tier, allowance left and when the period and subscription end.
CREATE FUNCTION my_balance(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (token_balance integer, tier text, allowance_left integer, period_ends_at timestamptz,
               subscription_ends_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company, 'balance.view');
BEGIN
    RETURN QUERY
    SELECT c.token_balance, t.name::text, allowance_available(c.id_client, now()),
        p.starts_at + sub.period_length,
           sub.ends_at
    FROM clients c
    LEFT JOIN subscriptions sub ON sub.id_client = c.id_client AND sub.starts_at <= now()
                                 AND (sub.ends_at IS NULL OR sub.ends_at > now())
    LEFT JOIN tiers t ON t.id_tier = sub.id_tier
    LEFT JOIN subscription_periods p ON p.id_subscription_period = period_at(c.id_client, now())
    WHERE c.id_client = v_client;
END $$;

-- Lists a company's current members with their roles and account status.
CREATE FUNCTION member_rows(p_id_company bigint)
RETURNS TABLE (id_membership bigint, id_user_account bigint, username text, full_name text, role text,
               joined_on date, account_status text)
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT m.id_membership, u.id_user_account, u.username::text, u.full_name::text, r.name::text,
           m.joined_on, u.status::text
    FROM memberships m JOIN user_accounts u ON u.id_user_account = m.id_user_account
    JOIN company_roles r ON r.id_company_role = membership_role_at(m.id_membership, now())
    WHERE m.id_company = p_id_company AND membership_current(m.id_membership, current_date)
    ORDER BY u.username;
$$;

-- Lists the current members of a company the user belongs to.
CREATE FUNCTION company_members(p_token text, p_id_company bigint)
RETURNS TABLE (id_membership bigint, id_user_account bigint, username text, full_name text, role text,
               joined_on date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM viewed_client(start_user_session(p_token), p_id_company);
    RETURN QUERY
    SELECT m.id_membership, m.id_user_account, m.username, m.full_name, m.role, m.joined_on
    FROM member_rows(p_id_company) m;
END $$;

-- Lists the spaces of a building that are free for a whole time, with what they cost.
CREATE FUNCTION find_free_spaces(p_token text, p_id_building bigint, p_starts_at timestamptz,
    p_ends_at timestamptz)
RETURNS TABLE (id_space bigint, space_name text, space_type text, capacity integer, token_cost integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM start_user_session(p_token);
    RETURN QUERY
    SELECT s.id_space, s.name::text, t.name::text, s.capacity, token_cost(s.id_space, p_starts_at, p_ends_at)
    FROM free_spaces(p_id_building, p_starts_at, p_ends_at) f(id)
    JOIN spaces s ON s.id_space = f.id JOIN space_types t ON t.id_space_type = s.id_space_type
    ORDER BY s.id_space;
END $$;

-- Lists every payment of a client with what it pays for and its invoice.
CREATE FUNCTION payments_of(p_id_client bigint)
RETURNS TABLE (id_payment bigint, amount numeric, id_currency character(3), status text,
               due_on date, paid_on date, pays_for text, token_count integer,
               id_subscription bigint, period_starts_at timestamptz, id_invoice bigint)
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT p.id_payment, p.amount, p.id_currency, p.status::text, p.due_on, p.paid_on,
           CASE WHEN p.id_token_purchase IS NOT NULL THEN 'token purchase'
                ELSE 'subscription period' END,
           tp.token_count, p.id_subscription, p.period_starts_at, ii.id_invoice
    FROM payments p
    LEFT JOIN token_purchases tp ON tp.id_token_purchase = p.id_token_purchase
    LEFT JOIN invoice_items ii ON ii.id_payment = p.id_payment
    WHERE p.id_payment = ANY (ARRAY(
              SELECT y.id_payment FROM token_purchases t
              JOIN payments y ON y.id_token_purchase = t.id_token_purchase
              WHERE t.id_client = p_id_client
              UNION ALL
              SELECT y.id_payment FROM subscriptions s
              JOIN payments y ON y.id_subscription = s.id_subscription
              WHERE s.id_client = p_id_client))
    ORDER BY p.due_on DESC, p.id_payment DESC;
$$;

-- Lists a client's pending payments that are past their due date.
CREATE FUNCTION unpaid_payments_of(p_id_client bigint)
RETURNS TABLE (id_payment bigint, amount numeric, id_currency character(3), due_on date,
               pays_for text)
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT p.id_payment, p.amount, p.id_currency, p.due_on, p.pays_for
    FROM payments_of(p_id_client) p
    WHERE p.status = 'pending' AND p.due_on < current_date
    ORDER BY p.due_on, p.id_payment;
$$;

-- Lists the overdue payments of the user or of their company.
CREATE FUNCTION my_unpaid_payments(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (id_payment bigint, amount numeric, id_currency character(3), due_on date, pays_for text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    RETURN QUERY SELECT * FROM unpaid_payments_of(acting_client(start_user_session(p_token), p_id_company,
                                                               'balance.view'));
END $$;

-- Lets staff list any client's overdue payments.
CREATE FUNCTION client_unpaid_payments(p_token text, p_id_client bigint)
RETURNS TABLE (id_payment bigint, amount numeric, id_currency character(3), due_on date, pays_for text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'invoice.issue');
    RETURN QUERY SELECT * FROM unpaid_payments_of(p_id_client);
END $$;

-- Lists the buildings in use. Public, no login needed.
CREATE FUNCTION list_buildings()
RETURNS TABLE (id_building bigint, name text, address text, time_zone text, description text,
               retired_on date)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT b.id_building, b.name::text, b.address::text, b.time_zone::text, b.description,
           b.retired_on
    FROM buildings b
    WHERE b.retired_on IS NULL OR b.retired_on > building_today(b.id_building)
    ORDER BY b.name;
$$;

-- Lists a building's floors, rooms and spaces with their positions and token costs. Public.
CREATE FUNCTION building_layout(p_id_building bigint)
RETURNS TABLE (id_floor bigint, floor_number integer, floor_outline text, floor_x numeric,
               floor_y numeric, id_room bigint, room_number text, room_outline text,
               room_x numeric, room_y numeric, id_space bigint, space_name text,
               id_space_type bigint, space_type text, capacity integer, description text,
               space_x numeric, space_y numeric, tokens_per_minute integer, retired_on date)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT f.id_floor, f.floor_number, fo.url, f.center_x, f.center_y,
           r.id_room, r.room_number::text, ro.url, r.center_x, r.center_y,
           s.id_space, s.name::text, s.id_space_type, t.name::text, s.capacity, s.description,
           s.center_x, s.center_y, space_token_cost(s.id_space, current_date),
           least(f.retired_on, r.retired_on, s.retired_on)
    FROM floors f
    LEFT JOIN outlines fo ON fo.id_outline = f.id_outline
    LEFT JOIN rooms r ON r.id_floor = f.id_floor
                     AND (r.retired_on IS NULL OR r.retired_on > building_today(f.id_building))
    LEFT JOIN outlines ro ON ro.id_outline = r.id_outline
    LEFT JOIN spaces s ON s.id_room = r.id_room
                      AND (s.retired_on IS NULL OR s.retired_on > building_today(f.id_building))
    LEFT JOIN space_types t ON t.id_space_type = s.id_space_type
    WHERE f.id_building = p_id_building
      AND (f.retired_on IS NULL OR f.retired_on > building_today(f.id_building))
    ORDER BY f.floor_number, r.room_number, s.name;
$$;

-- Lists the kinds of spaces in use. Public.
CREATE FUNCTION list_space_types()
RETURNS TABLE (id_space_type bigint, name text, description text, retired_on date)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT t.id_space_type, t.name::text, t.description, t.retired_on
    FROM space_types t
    WHERE t.retired_on IS NULL OR t.retired_on > current_date
    ORDER BY t.name;
$$;

-- Lists a building's opening hours on a date, today by default. Public.
CREATE FUNCTION opening_hours_of(p_id_building bigint, p_on date DEFAULT NULL)
RETURNS TABLE (weekday smallint, opens_at time, closes_at time, valid_from date)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT DISTINCT ON (o.weekday) o.weekday, o.opens_at, o.closes_at, o.valid_from
    FROM opening_hours o
    WHERE o.id_building = p_id_building
      AND o.valid_from <= coalesce(p_on, building_today(p_id_building))
    ORDER BY o.weekday, o.valid_from DESC;
$$;

-- Lists the days a building will be closed. Public.
CREATE FUNCTION closed_days_of(p_id_building bigint)
RETURNS TABLE (closed_on date, reason text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT d.closed_on, d.reason::text
    FROM closed_days d
    WHERE d.id_building = p_id_building AND d.closed_on >= building_today(p_id_building)
    ORDER BY d.closed_on;
$$;

-- Lists a building's spaces that are or will be out of order. Public.
CREATE FUNCTION out_of_order_spaces(p_id_building bigint)
RETURNS TABLE (id_out_of_order_period bigint, id_space bigint, space_name text,
               starts_at timestamptz, ends_at timestamptz, reason text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT o.id_out_of_order_period, o.id_space, s.name::text, o.starts_at, o.ends_at,
           o.reason::text
    FROM out_of_order_periods o JOIN spaces s ON s.id_space = o.id_space
    WHERE o.id_space = ANY (building_spaces(p_id_building))
      AND (o.ends_at IS NULL OR o.ends_at > now())
    ORDER BY o.starts_at, o.id_space;
$$;

-- Lists the subscription tiers with today's prices and allowances. Public.
CREATE FUNCTION list_tiers()
RETURNS TABLE (id_tier bigint, name text, tier_position integer, retired_on date, tokens integer,
               id_currency character(3), price numeric)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT t.id_tier, t.name::text, t.position, t.retired_on,
           tier_allowance(t.id_tier, current_date), c.id_currency,
           tier_price(t.id_tier, c.id_currency, current_date)
    FROM tiers t CROSS JOIN currencies c
    WHERE (c.retired_on IS NULL OR c.retired_on > current_date)
      AND tier_price(t.id_tier, c.id_currency, current_date) IS NOT NULL
    ORDER BY t.position, c.id_currency;
$$;

-- Lists the currencies with today's token price. Public.
CREATE FUNCTION list_currencies()
RETURNS TABLE (id_currency character(3), retired_on date, token_price numeric)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT c.id_currency, c.retired_on, token_price(c.id_currency, current_date)
    FROM currencies c
    ORDER BY c.id_currency;
$$;

-- Lists the company roles with what they inherit and their permissions. Public.
CREATE FUNCTION list_company_roles()
RETURNS TABLE (id_company_role bigint, name text, id_inherits_from_company_role bigint,
               own_permissions text[], all_permissions text[])
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT r.id_company_role, r.name::text, r.id_inherits_from_company_role,
           ARRAY(SELECT p.code::text FROM company_role_permissions rp
                 JOIN company_permissions p ON p.id_company_permission = rp.id_company_permission
                 WHERE rp.id_company_role = r.id_company_role ORDER BY p.code),
           ARRAY(SELECT p.code::text FROM company_permissions p
                 WHERE company_role_has_permission(r.id_company_role, p.code) ORDER BY p.code)
    FROM company_roles r
    ORDER BY r.id_company_role;
$$;

-- Shows the user's own account and token balance.
CREATE FUNCTION my_profile(p_token text)
RETURNS TABLE (id_user_account bigint, id_client bigint, username text, full_name text,
               email text, phone_number text, status text, created_at timestamptz,
               token_balance integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    RETURN QUERY
    SELECT u.id_user_account, u.id_client, u.username::text, u.full_name::text, u.email::text,
           u.phone_number::text, u.status::text, u.created_at, c.token_balance
    FROM user_accounts u JOIN clients c ON c.id_client = u.id_client
    WHERE u.id_user_account = v_user;
END $$;

-- Lists the companies the user is a member of, with their role in each.
CREATE FUNCTION my_companies(p_token text)
RETURNS TABLE (id_company bigint, name text, status text, id_membership bigint, role text,
               joined_on date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    RETURN QUERY
    SELECT c.id_company, c.name::text, c.status::text, m.id_membership, r.name::text,
           m.joined_on
    FROM memberships m JOIN companies c ON c.id_company = m.id_company
    JOIN company_roles r ON r.id_company_role = membership_role_at(m.id_membership, now())
    WHERE m.id_user_account = v_user AND membership_current(m.id_membership, current_date)
    ORDER BY c.name;
END $$;

-- Lists the invitations waiting for the user's answer.
CREATE FUNCTION my_invitations(p_token text)
RETURNS TABLE (id_invitation bigint, id_company bigint, company_name text, role text,
               sender_username text, sent_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    RETURN QUERY
    SELECT i.id_invitation, i.id_company, c.name::text, r.name::text, u.username::text,
           i.sent_at
    FROM invitations i JOIN companies c ON c.id_company = i.id_company
    JOIN company_roles r ON r.id_company_role = i.id_company_role
    JOIN user_accounts u ON u.id_user_account = i.id_sender_user_account
    WHERE i.id_recipient_user_account = v_user AND i.status = 'pending'
    ORDER BY i.sent_at DESC;
END $$;

-- Lists every invitation a company has sent.
CREATE FUNCTION company_invitations(p_token text, p_id_company bigint)
RETURNS TABLE (id_invitation bigint, id_recipient_user_account bigint, recipient_username text,
               recipient_full_name text, role text, status text, sent_at timestamptz,
               answered_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_company_permission(start_user_session(p_token), p_id_company, 'member.invite');
    RETURN QUERY
    SELECT i.id_invitation, i.id_recipient_user_account, u.username::text, u.full_name::text,
           r.name::text, i.status::text, i.sent_at, i.answered_at
    FROM invitations i JOIN user_accounts u ON u.id_user_account = i.id_recipient_user_account
    JOIN company_roles r ON r.id_company_role = i.id_company_role
    WHERE i.id_company = p_id_company
    ORDER BY i.sent_at DESC;
END $$;

-- Lists the subscriptions of the user or their company, with the current period's allowance.
CREATE FUNCTION my_subscriptions(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (id_subscription bigint, id_tier bigint, tier text, id_currency character(3),
               starts_at timestamptz, ends_at timestamptz, end_reason text,
               id_payment_method bigint, card_last4 text, period_starts_at timestamptz,
               allowance_left integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company,
                                     'subscription.manage');
BEGIN
    RETURN QUERY
    SELECT s.id_subscription, s.id_tier, t.name::text, s.id_currency, s.starts_at, s.ends_at,
           s.end_reason::text, s.id_payment_method, pm.card_last4::text, p.starts_at,
           p.allowance_left
    FROM subscriptions s JOIN tiers t ON t.id_tier = s.id_tier
    JOIN payment_methods pm ON pm.id_payment_method = s.id_payment_method
    LEFT JOIN subscription_periods p ON p.id_subscription = s.id_subscription
                                    AND p.id_subscription_period = period_at(v_client, now())
    WHERE s.id_client = v_client
    ORDER BY s.starts_at DESC;
END $$;

-- Lists the weekly bookings of the user or their company.
CREATE FUNCTION my_periodic_reservations(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (id_periodic_reservation bigint, id_reservation bigint, id_space bigint,
               space_name text, weekday smallint, start_time time, end_time time,
               starts_on date, ends_on date, status text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_client bigint := viewed_client(start_user_session(p_token), p_id_company);
BEGIN
    RETURN QUERY
    SELECT p.id_periodic_reservation, p.id_reservation, p.id_space, sp.name::text, p.weekday,
           p.start_time, p.end_time, p.starts_on, p.ends_on, p.status::text
    FROM periodic_reservations p JOIN reservations r ON r.id_reservation = p.id_reservation
    JOIN spaces sp ON sp.id_space = p.id_space
    WHERE r.id_client = v_client
    ORDER BY p.starts_on DESC, p.id_periodic_reservation;
END $$;

-- Lists every payment of the user or their company.
CREATE FUNCTION my_payments(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (id_payment bigint, amount numeric, id_currency character(3), status text,
               due_on date, paid_on date, pays_for text, token_count integer,
               id_subscription bigint, period_starts_at timestamptz, id_invoice bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    RETURN QUERY SELECT * FROM payments_of(acting_client(start_user_session(p_token),
                                                         p_id_company, 'balance.view'));
END $$;

-- Lists the saved cards of the user or their company.
CREATE FUNCTION my_payment_methods(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (id_payment_method bigint, provider_reference text, card_last4 text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company,
                                     'subscription.manage');
BEGIN
    RETURN QUERY
    SELECT m.id_payment_method, m.provider_reference::text, m.card_last4::text
    FROM payment_methods m
    WHERE m.id_client = v_client
    ORDER BY m.id_payment_method;
END $$;

-- Lists the invoices of the user or their company.
CREATE FUNCTION my_invoices(p_token text, p_id_company bigint DEFAULT NULL)
RETURNS TABLE (id_invoice bigint, invoice_number text, issued_at timestamptz,
               billing_data_copy text, id_payment bigint, amount numeric,
               id_currency character(3))
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company, 'balance.view');
BEGIN
    RETURN QUERY
    SELECT i.id_invoice, i.invoice_number::text, i.issued_at, i.billing_data_copy,
           p.id_payment, p.amount, p.id_currency
    FROM invoices i JOIN invoice_items ii ON ii.id_invoice = i.id_invoice
    JOIN payments p ON p.id_payment = ii.id_payment
    WHERE i.id_client = v_client
    ORDER BY i.issued_at DESC, p.id_payment;
END $$;

-- Returns requests with their company, asker, space and times, for the request ids given.
CREATE FUNCTION request_rows(p_ids bigint[])
RETURNS TABLE (id_request bigint, id_company bigint, company_name text,
               id_asker_user_account bigint, asker_username text, kind text, id_space bigint,
               space_name text, starts_at timestamptz, ends_at timestamptz,
               id_user_account bigint, id_user_group bigint, status text,
               decided_at timestamptz, response_message text)
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT q.id_request, q.id_receiver_company, c.name::text, q.id_asker_user_account,
           u.username::text,
           CASE WHEN rr.id_request IS NOT NULL THEN 'reservation' ELSE 'access' END,
           sp.id_space, sp.name::text, coalesce(rr.starts_at, ar.starts_at),
           coalesce(rr.ends_at, ar.ends_at), ar.id_user_account, ar.id_user_group,
           q.status::text, q.decided_at, q.response_message
    FROM requests q JOIN companies c ON c.id_company = q.id_receiver_company
    JOIN user_accounts u ON u.id_user_account = q.id_asker_user_account
    LEFT JOIN reservation_requests rr ON rr.id_request = q.id_request
    LEFT JOIN access_requests ar ON ar.id_request = q.id_request
    LEFT JOIN spaces sp ON sp.id_space = coalesce(rr.id_space, ar.id_space)
    WHERE q.id_request = ANY (p_ids);
$$;

-- Lists the requests the user has made and their answers.
CREATE FUNCTION my_requests(p_token text)
RETURNS TABLE (id_request bigint, id_company bigint, company_name text,
               id_asker_user_account bigint, asker_username text, kind text, id_space bigint,
               space_name text, starts_at timestamptz, ends_at timestamptz,
               id_user_account bigint, id_user_group bigint, status text,
               decided_at timestamptz, response_message text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    RETURN QUERY
    SELECT * FROM request_rows(ARRAY(SELECT r.id_request FROM requests r
                                     WHERE r.id_asker_user_account = v_user)) q
    ORDER BY q.id_request DESC;
END $$;

-- Lists a company's requests for the members who decide them, pending ones by default.
CREATE FUNCTION company_requests(p_token text, p_id_company bigint, p_status text DEFAULT 'pending')
RETURNS TABLE (id_request bigint, id_company bigint, company_name text,
               id_asker_user_account bigint, asker_username text, kind text, id_space bigint,
               space_name text, starts_at timestamptz, ends_at timestamptz,
               id_user_account bigint, id_user_group bigint, status text,
               decided_at timestamptz, response_message text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_company_permission(start_user_session(p_token), p_id_company,
                                       'request.decide');
    RETURN QUERY
    SELECT * FROM request_rows(ARRAY(SELECT r.id_request FROM requests r
                                     WHERE r.id_receiver_company = p_id_company
                                       AND (p_status IS NULL OR r.status::text = p_status))) q
    ORDER BY q.id_request DESC;
END $$;

-- Lists a company's groups and who is in them.
CREATE FUNCTION company_groups(p_token text, p_id_company bigint)
RETURNS TABLE (id_user_group bigint, group_name text, created_on date,
               id_group_membership bigint, id_user_account bigint, username text,
               starts_on date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM viewed_client(start_user_session(p_token), p_id_company);
    RETURN QUERY
    SELECT g.id_user_group, g.name::text, g.created_on, gm.id_group_membership,
           gm.id_user_account, u.username::text, gm.starts_on
    FROM user_groups g
    LEFT JOIN group_memberships gm ON gm.id_user_group = g.id_user_group
                                  AND gm.starts_on <= current_date
                                  AND (gm.ends_on IS NULL OR gm.ends_on > current_date)
    LEFT JOIN user_accounts u ON u.id_user_account = gm.id_user_account
    WHERE g.id_company = p_id_company
    ORDER BY g.name, u.username;
END $$;

-- Returns the status of a reservation's single or periodic part.
CREATE FUNCTION reservation_status(p_id_reservation bigint) RETURNS text
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT coalesce((SELECT s.status::text FROM single_reservations s
                     WHERE s.id_reservation = p_id_reservation),
                    (SELECT p.status::text FROM periodic_reservations p
                     WHERE p.id_reservation = p_id_reservation));
$$;

-- Tells whether an access grant still lets anyone in: not revoked, not over, and with a confirmed booking
-- inside it.
CREATE FUNCTION grant_usable(p_id_access_grant bigint) RETURNS boolean
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT EXISTS (
        SELECT 1 FROM access_grants g
        JOIN single_reservations s
          ON s.id_reservation = g.id_reservation
          OR s.id_periodic_reservation = (SELECT p.id_periodic_reservation
                                          FROM periodic_reservations p
                                          WHERE p.id_reservation = g.id_reservation)
        WHERE g.id_access_grant = p_id_access_grant AND g.revoked_at IS NULL
          AND s.status = 'confirmed' AND s.starts_at < g.ends_at AND s.ends_at > g.starts_at
          AND s.ends_at > now() AND g.ends_at > now());
$$;

-- Lists who has been given access to a reservation and whether each grant still works.
CREATE FUNCTION reservation_access(p_token text, p_id_reservation bigint)
RETURNS TABLE (id_access_grant bigint, id_receiver_user_account bigint,
               receiver_username text, id_user_group bigint, group_name text,
               starts_at timestamptz, ends_at timestamptz, revoked_at timestamptz,
               from_request boolean, reservation_status text, usable boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM may_give_access(start_user_session(p_token), p_id_reservation);
    RETURN QUERY
    SELECT a.id_access_grant, a.id_receiver_user_account, u.username::text, a.id_user_group,
           g.name::text, a.starts_at, a.ends_at, a.revoked_at, a.id_access_request IS NOT NULL,
           reservation_status(a.id_reservation), grant_usable(a.id_access_grant)
    FROM access_grants a
    LEFT JOIN user_accounts u ON u.id_user_account = a.id_receiver_user_account
    LEFT JOIN user_groups g ON g.id_user_group = a.id_user_group
    WHERE a.id_reservation = p_id_reservation
    ORDER BY a.starts_at, a.id_access_grant;
END $$;

-- Lists the places the user can get into thanks to access grants.
CREATE FUNCTION my_access(p_token text)
RETURNS TABLE (id_access_grant bigint, id_space bigint, space_name text, id_building bigint,
               building_name text, starts_at timestamptz, ends_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    RETURN QUERY
    SELECT a.id_access_grant, sp.id_space, sp.name::text, b.id_building, b.name::text,
           a.starts_at, a.ends_at
    FROM access_grants a
    JOIN spaces sp ON sp.id_space = reservation_space(a.id_reservation)
    JOIN buildings b ON b.id_building = space_building(sp.id_space)
    WHERE grant_usable(a.id_access_grant)
      AND (a.id_receiver_user_account = v_user
           OR EXISTS (SELECT 1 FROM group_memberships gm
                      WHERE gm.id_user_group = a.id_user_group AND gm.id_user_account = v_user
                        AND gm.starts_on <= current_date
                        AND (gm.ends_on IS NULL OR gm.ends_on > current_date)))
    ORDER BY a.starts_at, a.id_access_grant;
END $$;

-- Lists staff members, or one of them, with their current and future roles.
CREATE FUNCTION staff_rows(p_id_staff_member bigint)
RETURNS TABLE (id_staff_member bigint, name text, email text, contact_data text,
               employed_from date, employed_until date, id_staff_role_assignment bigint,
               role text, id_building bigint, building_name text, starts_at timestamptz,
               ends_at timestamptz)
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT m.id_staff_member, m.name::text, m.email::text, m.contact_data::text,
           m.employed_from, m.employed_until, a.id_staff_role_assignment, r.name::text,
           a.id_building, b.name::text, a.starts_at, a.ends_at
    FROM staff_members m
    LEFT JOIN staff_role_assignments a ON a.id_staff_member = m.id_staff_member
                                      AND (a.ends_at IS NULL OR a.ends_at > now())
    LEFT JOIN staff_roles r ON r.id_staff_role = a.id_staff_role
    LEFT JOIN buildings b ON b.id_building = a.id_building
    WHERE p_id_staff_member IS NULL OR m.id_staff_member = p_id_staff_member
    ORDER BY m.name, m.id_staff_member, a.starts_at;
$$;

-- Shows a staff member their own details and roles.
CREATE FUNCTION staff_profile(p_token text)
RETURNS TABLE (id_staff_member bigint, name text, email text, contact_data text,
               employed_from date, employed_until date, id_staff_role_assignment bigint,
               role text, id_building bigint, building_name text, starts_at timestamptz,
               ends_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    RETURN QUERY SELECT * FROM staff_rows(start_staff_session(p_token));
END $$;

-- Lists every staff member with their roles, for staff managers.
CREATE FUNCTION list_staff(p_token text)
RETURNS TABLE (id_staff_member bigint, name text, email text, contact_data text,
               employed_from date, employed_until date, id_staff_role_assignment bigint,
               role text, id_building bigint, building_name text, starts_at timestamptz,
               ends_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff.manage');
    RETURN QUERY SELECT * FROM staff_rows(NULL);
END $$;

-- Lists the payments made to a staff member.
CREATE FUNCTION list_staff_payments(p_token text, p_id_staff_member bigint)
RETURNS TABLE (id_staff_payment bigint, amount numeric, id_currency character(3), paid_on date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff.pay');
    RETURN QUERY
    SELECT p.id_staff_payment, p.amount, p.id_currency, p.paid_on
    FROM staff_payments p
    WHERE p.id_staff_member = p_id_staff_member
    ORDER BY p.paid_on DESC, p.id_staff_payment DESC;
END $$;

-- Lists the staff roles with what they inherit and their permissions.
CREATE FUNCTION list_staff_roles(p_token text)
RETURNS TABLE (id_staff_role bigint, name text, id_inherits_from_staff_role bigint,
               own_permissions text[], all_permissions text[])
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM start_staff_session(p_token);
    RETURN QUERY
    SELECT r.id_staff_role, r.name::text, r.id_inherits_from_staff_role,
           ARRAY(SELECT p.code::text FROM staff_role_permissions rp
                 JOIN staff_permissions p ON p.id_staff_permission = rp.id_staff_permission
                 WHERE rp.id_staff_role = r.id_staff_role ORDER BY p.code),
           ARRAY(SELECT p.code::text FROM staff_permissions p
                 WHERE staff_role_has_permission(r.id_staff_role, p.code) ORDER BY p.code)
    FROM staff_roles r
    ORDER BY r.id_staff_role;
END $$;

-- Lists every staff permission code.
CREATE FUNCTION list_staff_permissions(p_token text)
RETURNS TABLE (id_staff_permission bigint, code text, description text,
               is_building_level boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM start_staff_session(p_token);
    RETURN QUERY
    SELECT p.id_staff_permission, p.code::text, p.description, p.is_building_level
    FROM staff_permissions p
    ORDER BY p.code;
END $$;

-- Lists every company permission code.
CREATE FUNCTION list_company_permissions(p_token text)
RETURNS TABLE (id_company_permission bigint, code text, description text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM start_staff_session(p_token);
    RETURN QUERY
    SELECT p.id_company_permission, p.code::text, p.description
    FROM company_permissions p
    ORDER BY p.code;
END $$;

-- Lists the settings and their values.
CREATE FUNCTION list_settings(p_token text)
RETURNS TABLE (code text, value interval, description text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM start_staff_session(p_token);
    RETURN QUERY
    SELECT s.code::text, s.value, s.description
    FROM settings s
    ORDER BY s.code;
END $$;

-- Lists the prices, allowances, token costs and opening hours that start later, so staff can check or
-- remove them.
CREATE FUNCTION planned_changes(p_token text)
RETURNS TABLE (kind text, id_building bigint, id_space bigint, id_tier bigint,
               id_currency character(3), weekday smallint, valid_from date, value text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM start_staff_session(p_token);
    RETURN QUERY
    SELECT * FROM (
        SELECT 'opening_hours'::text, o.id_building, NULL::bigint, NULL::bigint,
               NULL::character(3), o.weekday, o.valid_from,
               o.opens_at::text || '-' || o.closes_at::text
        FROM opening_hours o WHERE o.valid_from > current_date
        UNION ALL
        SELECT 'space_token_cost', space_building(c.id_space), c.id_space, NULL, NULL, NULL,
               c.valid_from, c.tokens_per_minute::text
        FROM space_token_costs c WHERE c.valid_from > current_date
        UNION ALL
        SELECT 'tier_price', NULL, NULL, p.id_tier, p.id_currency, NULL, p.valid_from,
               p.price::text
        FROM tier_prices p WHERE p.valid_from > current_date
        UNION ALL
        SELECT 'tier_allowance', NULL, NULL, a.id_tier, NULL, NULL, a.valid_from,
               a.tokens::text
        FROM tier_allowances a WHERE a.valid_from > current_date
        UNION ALL
        SELECT 'token_price', NULL, NULL, NULL, t.id_currency, NULL, t.valid_from,
               t.price::text
        FROM token_prices t WHERE t.valid_from > current_date
    ) x
    ORDER BY 7, 1;
END $$;

-- Lets staff search users and companies by name, username or email.
CREATE FUNCTION find_clients(p_token text, p_search text)
RETURNS TABLE (id_client bigint, kind text, id_user_account bigint, id_company bigint,
               name text, email text, status text, token_balance integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
    v_like text := '%' || lower(btrim(p_search)) || '%';
BEGIN
    IF NOT (staff_has_permission(v_staff, 'client.block')
            OR staff_has_permission(v_staff, 'invoice.issue')
            OR staff_has_permission(v_staff, 'company_owner.reassign')) THEN
        PERFORM raise_rule('staff_permission', format('staff member %s may not look up clients',
                                                      v_staff));
    END IF;
    RETURN QUERY
    SELECT * FROM (
        SELECT u.id_client, 'user'::text, u.id_user_account, NULL::bigint,
               u.full_name::text || ' (' || u.username::text || ')', u.email::text,
               u.status::text, c.token_balance
        FROM user_accounts u JOIN clients c ON c.id_client = u.id_client
        WHERE lower(u.username) LIKE v_like OR lower(u.full_name) LIKE v_like
           OR lower(u.email) LIKE v_like
        UNION ALL
        SELECT co.id_client, 'company', NULL, co.id_company, co.name::text, co.email::text,
               co.status::text, c.token_balance
        FROM companies co JOIN clients c ON c.id_client = co.id_client
        WHERE lower(co.name) LIKE v_like OR lower(co.email) LIKE v_like
    ) x
    ORDER BY 5
    LIMIT 50;
END $$;

-- Lets staff list a client's payments, to issue invoices.
CREATE FUNCTION client_payments(p_token text, p_id_client bigint)
RETURNS TABLE (id_payment bigint, amount numeric, id_currency character(3), status text,
               due_on date, paid_on date, pays_for text, token_count integer,
               id_subscription bigint, period_starts_at timestamptz, id_invoice bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'invoice.issue');
    RETURN QUERY SELECT * FROM payments_of(p_id_client);
END $$;

-- Lets staff see a company's members, to pick a new owner when all owners are blocked.
CREATE FUNCTION staff_company_members(p_token text, p_id_company bigint)
RETURNS TABLE (id_membership bigint, id_user_account bigint, username text, full_name text,
               role text, joined_on date, account_status text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'company_owner.reassign');
    RETURN QUERY SELECT * FROM member_rows(p_id_company);
END $$;

-- Lists a building's singles in a time range, for staff who may cancel them.
CREATE FUNCTION building_reservations(p_token text, p_id_building bigint,
                                      p_from timestamptz, p_to timestamptz)
RETURNS TABLE (id_single_reservation bigint, id_reservation bigint,
               id_periodic_reservation bigint, id_client bigint, client_name text,
               id_space bigint, space_name text, starts_at timestamptz, ends_at timestamptz,
               status text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'reservation.cancel',
                                     p_id_building);
    RETURN QUERY
    SELECT s.id_single_reservation, s.id_reservation, s.id_periodic_reservation, r.id_client,
           coalesce(u.full_name, co.name)::text, s.id_space, sp.name::text, s.starts_at,
           s.ends_at, s.status::text
    FROM single_reservations s JOIN reservations r ON r.id_reservation = s.id_reservation
    JOIN spaces sp ON sp.id_space = s.id_space
    LEFT JOIN user_accounts u ON u.id_client = r.id_client
    LEFT JOIN companies co ON co.id_client = r.id_client
    WHERE s.id_space = ANY (building_spaces(p_id_building))
      AND s.starts_at < p_to AND s.ends_at > p_from
    ORDER BY s.starts_at, sp.name;
END $$;

-- Lists who went in and out of a building's spaces in a time range.
CREATE FUNCTION entry_log(p_token text, p_id_building bigint, p_from timestamptz,
                          p_to timestamptz)
RETURNS TABLE (id_entry_log bigint, occurred_at timestamptz, direction text, id_space bigint,
               space_name text, id_user_account bigint, id_staff_member bigint, person text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'building.manage',
                                     p_id_building);
    RETURN QUERY
    SELECT e.id_entry_log, e.occurred_at, e.direction::text, e.id_space, sp.name::text,
           t.id_user_account, t.id_staff_member, coalesce(u.username, m.name)::text
    FROM entry_logs e JOIN access_tokens t ON t.id_access_token = e.id_access_token
    JOIN spaces sp ON sp.id_space = e.id_space
    LEFT JOIN user_accounts u ON u.id_user_account = t.id_user_account
    LEFT JOIN staff_members m ON m.id_staff_member = t.id_staff_member
    WHERE e.id_space = ANY (building_spaces(p_id_building))
      AND e.occurred_at >= p_from AND e.occurred_at < p_to
    ORDER BY e.occurred_at, e.id_entry_log;
END $$;

-- Lists the change history of one table, or one record, with secrets left out.
CREATE FUNCTION change_history_of(p_token text, p_table text, p_key jsonb DEFAULT NULL,
                                  p_limit integer DEFAULT 100)
RETURNS TABLE (id_change_history_entry bigint, changed_at timestamptz, changed_table text,
               changed_record_key jsonb, old_value jsonb, new_value jsonb,
               id_user_account bigint, id_staff_member bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_hidden text[] := '{password_hash,bank_account_number,payroll_info}';
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'history.view');
    RETURN QUERY
    SELECT h.id_change_history_entry, h.changed_at, h.changed_table::text,
           h.changed_record_key, h.old_value::jsonb - v_hidden, h.new_value::jsonb - v_hidden,
           h.id_user_account, h.id_staff_member
    FROM change_history_entries h
    WHERE h.changed_table = p_table AND (p_key IS NULL OR h.changed_record_key @> p_key)
    ORDER BY h.id_change_history_entry DESC
    LIMIT least(greatest(p_limit, 1), 1000);
END $$;

COMMIT;
