BEGIN TRANSACTION;

-- Refuses a date in the past; staff changes take effect today or later.
CREATE FUNCTION require_today_or_later(p_on date) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF p_on < current_date THEN
        PERFORM raise_rule('change_from_today', 'changes take effect today or later');
    END IF;
END $$;

-- Adds a building with its time zone.
CREATE PROCEDURE add_building(p_token text, p_name text, p_address text, p_time_zone text, p_description text,
                              INOUT p_id_building bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'building.create');
    INSERT INTO buildings (name, address, time_zone, description)
    VALUES (p_name, p_address, p_time_zone, p_description) RETURNING id_building INTO p_id_building;
END $$;

-- Changes a building's name, address and description, and its time zone if there are no bookings ahead.
CREATE PROCEDURE change_building(p_token text, p_id_building bigint, p_name text, p_address text,
                                 p_description text, p_time_zone text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'building.manage', p_id_building);
    UPDATE buildings SET name = p_name, address = p_address, description = p_description,
           time_zone = coalesce(p_time_zone, time_zone)
    WHERE id_building = p_id_building;
END $$;

-- Adds a floor to a building.
CREATE PROCEDURE add_floor(p_token text, p_id_building bigint, p_floor_number integer,
                           INOUT p_id_floor bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'building.manage', p_id_building);
    INSERT INTO floors (id_building, floor_number) VALUES (p_id_building, p_floor_number)
    RETURNING id_floor INTO p_id_floor;
END $$;

-- Adds a room on a floor.
CREATE PROCEDURE add_room(p_token text, p_id_floor bigint, p_room_number text,
    INOUT p_id_room bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'space.manage',
                                     (SELECT id_building FROM floors WHERE id_floor = p_id_floor));
    INSERT INTO rooms (id_floor, room_number) VALUES (p_id_floor,
        p_room_number) RETURNING id_room INTO p_id_room;
END $$;

-- Adds a kind of space, such as a meeting room or a desk.
CREATE PROCEDURE add_space_type(p_token text, p_name text, p_description text,
                                INOUT p_id_space_type bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'space_type.manage');
    INSERT INTO space_types (name, description) VALUES (p_name, p_description)
    RETURNING id_space_type INTO p_id_space_type;
END $$;

-- Stops a space type from being used for new spaces from a date.
CREATE PROCEDURE retire_space_type(p_token text, p_id_space_type bigint, p_on date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'space_type.manage');
    PERFORM require_today_or_later(p_on);
    UPDATE space_types SET retired_on = p_on WHERE id_space_type = p_id_space_type;
END $$;

-- Adds a bookable space to a room with its first token cost per minute.
CREATE PROCEDURE add_space(p_token text, p_id_room bigint, p_id_space_type bigint, p_name text,
    p_capacity integer,
                           p_tokens_per_minute integer, INOUT p_id_space bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'space.manage',
        (SELECT f.id_building FROM rooms r
            JOIN floors f ON f.id_floor = r.id_floor WHERE r.id_room = p_id_room));
    IF (SELECT retired_on FROM space_types WHERE id_space_type = p_id_space_type) <= current_date THEN
        PERFORM raise_rule('space_type_current', format('space type %s is retired', p_id_space_type));
    END IF;
    INSERT INTO spaces (id_room, id_space_type, name, capacity) VALUES (p_id_room, p_id_space_type,
        p_name, p_capacity)
    RETURNING id_space INTO p_id_space;
    INSERT INTO space_token_costs (id_space, tokens_per_minute, valid_from)
    VALUES (p_id_space, p_tokens_per_minute, current_date);
END $$;

-- Changes a space's name, capacity and description.
CREATE PROCEDURE change_space(p_token text, p_id_space bigint, p_name text, p_capacity integer,
    p_description text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'space.manage',
        space_building(p_id_space));
    UPDATE spaces SET name = p_name, capacity = p_capacity,
        description = p_description WHERE id_space = p_id_space;
END $$;

-- Takes a building, floor, room or space out of use from a date, cancelling the bookings that fall after it
-- and ending the weekly bookings on it.
CREATE PROCEDURE retire_place(p_token text, p_kind text, p_id bigint, p_on date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
    v_spaces bigint[];
BEGIN
    PERFORM require_today_or_later(p_on);
    CASE p_kind
        WHEN 'building' THEN
            PERFORM require_staff_permission(v_staff, 'building.manage', p_id);
            UPDATE buildings SET retired_on = p_on WHERE id_building = p_id;
            v_spaces := building_spaces(p_id);
        WHEN 'floor' THEN
            PERFORM require_staff_permission(v_staff, 'building.manage',
                                             (SELECT id_building FROM floors WHERE id_floor = p_id));
            UPDATE floors SET retired_on = p_on WHERE id_floor = p_id;
            v_spaces := ARRAY(SELECT s.id_space FROM spaces s JOIN rooms r ON r.id_room = s.id_room
                              WHERE r.id_floor = p_id);
        WHEN 'room' THEN
            PERFORM require_staff_permission(v_staff, 'space.manage', (SELECT f.id_building FROM rooms r
                JOIN floors f ON f.id_floor = r.id_floor WHERE r.id_room = p_id));
            UPDATE rooms SET retired_on = p_on WHERE id_room = p_id;
            v_spaces := ARRAY(SELECT id_space FROM spaces WHERE id_room = p_id);
        WHEN 'space' THEN
            PERFORM require_staff_permission(v_staff, 'space.manage', space_building(p_id));
            UPDATE spaces SET retired_on = p_on WHERE id_space = p_id;
            v_spaces := ARRAY[p_id];
        ELSE
            PERFORM raise_rule('place_kind', 'a place is a building, floor, room or space');
    END CASE;
    IF NOT FOUND THEN
        PERFORM raise_rule('place_exists', format('there is no %s %s', p_kind, p_id));
    END IF;
    PERFORM cancel_broken_singles(v_staff, v_spaces, 'space_not_retired', 'space retired');
    PERFORM end_retired_periodics(v_spaces);
END $$;

-- Sets a building's opening hours for one weekday from a date, and cancels the bookings that fall outside
-- the new hours.
CREATE PROCEDURE set_opening_hours(p_token text, p_id_building bigint, p_weekday integer, p_opens_at time,
                                   p_closes_at time, p_valid_from date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
    v_spaces bigint[] := building_spaces(p_id_building);
BEGIN
    PERFORM require_staff_permission(v_staff, 'building.manage', p_id_building);
    PERFORM require_today_or_later(p_valid_from);
    INSERT INTO opening_hours (id_building, weekday, opens_at, closes_at, valid_from)
    VALUES (p_id_building, p_weekday, p_opens_at, p_closes_at, p_valid_from)
    ON CONFLICT (id_building, weekday, valid_from) DO UPDATE SET opens_at = EXCLUDED.opens_at,
                                                               closes_at = EXCLUDED.closes_at;
    UPDATE periodic_reservations p SET status = 'ended', ends_on = greatest(p.starts_on, p_valid_from - 1)
    WHERE p.id_space = ANY (v_spaces) AND p.status <> 'ended' AND p.weekday = p_weekday
      AND (p.ends_on IS NULL OR p.ends_on >= p_valid_from)
      AND (p.start_time < p_opens_at OR (p_closes_at <> '00:00' AND p.end_time > p_closes_at));
    PERFORM cancel_broken_singles(v_staff, v_spaces, 'booking_within_hours', 'opening hours changed');
END $$;

-- Closes a building for a day; bookings that day are cancelled with a full return.
CREATE PROCEDURE add_closed_day(p_token text, p_id_building bigint, p_closed_on date, p_reason text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'building.manage', p_id_building);
    PERFORM require_today_or_later(p_closed_on);
    INSERT INTO closed_days (id_building, closed_on, reason) VALUES (p_id_building, p_closed_on, p_reason);
END $$;

-- Marks a space out of order for a time or until further notice, cancelling the bookings it hits.
CREATE PROCEDURE mark_out_of_order(p_token text, p_id_space bigint, p_starts_at timestamptz,
    p_ends_at timestamptz,
                                   p_reason text, INOUT p_id_out_of_order_period bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
BEGIN
    PERFORM require_staff_permission(v_staff, 'space.out_of_order', space_building(p_id_space));
    INSERT INTO out_of_order_periods (id_space, id_staff_member, starts_at, ends_at, reason)
    VALUES (p_id_space, v_staff, greatest(p_starts_at, now()), p_ends_at, p_reason)
    RETURNING id_out_of_order_period INTO p_id_out_of_order_period;
END $$;

-- Ends an out-of-order period, now or at a later time.
CREATE PROCEDURE end_out_of_order(p_token text, p_id_out_of_order_period bigint,
    p_ends_at timestamptz DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
    v_o out_of_order_periods%ROWTYPE;
BEGIN
    SELECT * INTO v_o FROM out_of_order_periods
        WHERE id_out_of_order_period = p_id_out_of_order_period FOR UPDATE;
    PERFORM require_staff_permission(v_staff, 'space.out_of_order', space_building(v_o.id_space));
    IF v_o.ends_at IS NOT NULL AND v_o.ends_at <= now() THEN
        PERFORM raise_rule('out_of_order_open', 'the out of order period has already ended');
    END IF;
    IF coalesce(p_ends_at, now()) <= v_o.starts_at THEN
        PERFORM raise_rule('out_of_order_open', 'the period ends after it starts');
    END IF;
    UPDATE out_of_order_periods SET ends_at = greatest(coalesce(p_ends_at, now()), now())
    WHERE id_out_of_order_period = p_id_out_of_order_period;
END $$;

-- Sets what a space costs per minute from a date; bookings already made keep their cost.
CREATE PROCEDURE set_space_token_cost(p_token text, p_id_space bigint, p_tokens_per_minute integer,
    p_valid_from date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'space.price', space_building(p_id_space));
    PERFORM require_today_or_later(p_valid_from);
    INSERT INTO space_token_costs (id_space, tokens_per_minute, valid_from)
    VALUES (p_id_space, p_tokens_per_minute, p_valid_from)
    ON CONFLICT (id_space, valid_from) DO UPDATE SET tokens_per_minute = EXCLUDED.tokens_per_minute;
END $$;

-- Sets a tier's price in a currency from a date.
CREATE PROCEDURE set_tier_price(p_token text, p_id_tier bigint, p_id_currency character(3), p_price numeric,
                                p_valid_from date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'price.manage');
    PERFORM require_today_or_later(p_valid_from);
    INSERT INTO tier_prices (id_tier, id_currency, price, valid_from) VALUES (p_id_tier, p_id_currency,
        p_price, p_valid_from)
    ON CONFLICT (id_tier, id_currency, valid_from) DO UPDATE SET price = EXCLUDED.price;
END $$;

-- Sets the price of a token in a currency from a date.
CREATE PROCEDURE set_token_price(p_token text, p_id_currency character(3), p_price numeric, p_valid_from date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'price.manage');
    PERFORM require_today_or_later(p_valid_from);
    INSERT INTO token_prices (id_currency, price, valid_from) VALUES (p_id_currency, p_price, p_valid_from)
    ON CONFLICT (id_currency, valid_from) DO UPDATE SET price = EXCLUDED.price;
END $$;

-- Sets how many allowance tokens a tier gives per period from a date.
CREATE PROCEDURE set_tier_allowance(p_token text, p_id_tier bigint, p_tokens integer, p_valid_from date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'tier.manage');
    PERFORM require_today_or_later(p_valid_from);
    INSERT INTO tier_allowances (id_tier, tokens, valid_from) VALUES (p_id_tier, p_tokens, p_valid_from)
    ON CONFLICT (id_tier, valid_from) DO UPDATE SET tokens = EXCLUDED.tokens;
END $$;

-- Adds a subscription tier at a position, with its allowance and a price in every currency.
CREATE PROCEDURE add_tier(p_token text, p_name text, p_position integer, p_tokens integer, p_prices jsonb,
                          INOUT p_id_tier bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'tier.manage');
    SET CONSTRAINTS uq_tier_position DEFERRED;
    UPDATE tiers SET position = position + 1 WHERE position >= p_position;
    INSERT INTO tiers (name, position) VALUES (p_name, p_position) RETURNING id_tier INTO p_id_tier;
    INSERT INTO tier_allowances (id_tier, tokens, valid_from) VALUES (p_id_tier, p_tokens, current_date);
    INSERT INTO tier_prices (id_tier, id_currency, price, valid_from)
    SELECT p_id_tier, key, value::numeric, current_date FROM jsonb_each_text(p_prices);
    SET CONSTRAINTS uq_tier_position IMMEDIATE;
END $$;

-- Stops new subscriptions on a tier from a date; running ones carry on.
CREATE PROCEDURE retire_tier(p_token text, p_id_tier bigint, p_on date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'tier.manage');
    PERFORM require_today_or_later(p_on);
    UPDATE tiers SET retired_on = p_on WHERE id_tier = p_id_tier;
END $$;

-- Adds a currency with its token price and a price for every tier.
CREATE PROCEDURE add_currency(p_token text, p_id_currency character(3), p_token_price numeric,
    p_tier_prices jsonb)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'currency.manage');
    INSERT INTO currencies (id_currency) VALUES (p_id_currency);
    INSERT INTO token_prices (id_currency, price, valid_from) VALUES (p_id_currency, p_token_price,
        current_date);
    INSERT INTO tier_prices (id_tier, id_currency, price, valid_from)
    SELECT key::bigint, p_id_currency, value::numeric, current_date FROM jsonb_each_text(p_tier_prices);
END $$;

-- Stops a currency from being used for anything new from a date.
CREATE PROCEDURE retire_currency(p_token text, p_id_currency character(3), p_on date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'currency.manage');
    PERFORM require_today_or_later(p_on);
    UPDATE currencies SET retired_on = p_on WHERE id_currency = p_id_currency;
END $$;

-- Adds a staff member with a hashed password.
CREATE PROCEDURE add_staff_member(p_token text, p_name text, p_email text, p_contact_data text,
                                  p_bank_account_number bytea, p_password text, p_employed_from date,
                                  INOUT p_id_staff_member bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff.manage');
    IF length(coalesce(p_password, '')) < 8 THEN
        PERFORM raise_rule('password_length', 'a password has at least 8 characters');
    END IF;
    INSERT INTO staff_members (name, email, contact_data, bank_account_number, employed_from, password_hash)
    VALUES (p_name, btrim(p_email), p_contact_data, p_bank_account_number, p_employed_from,
            crypt(p_password, gen_salt('bf')))
    RETURNING id_staff_member INTO p_id_staff_member;
END $$;

-- Gives a staff member a role, in one building or everywhere, from now or a later time.
CREATE PROCEDURE assign_staff_role(p_token text, p_id_staff_member bigint, p_id_staff_role bigint,
                                   p_id_building bigint, p_starts_at timestamptz DEFAULT NULL,
                                   INOUT p_id_staff_role_assignment bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff.manage');
    INSERT INTO staff_role_assignments (id_staff_member, id_staff_role, id_building, starts_at)
    VALUES (p_id_staff_member, p_id_staff_role, p_id_building, greatest(coalesce(p_starts_at, now()), now()))
    RETURNING id_staff_role_assignment INTO p_id_staff_role_assignment;
END $$;

-- Ends a staff member's role assignment now or later.
CREATE PROCEDURE end_staff_role(p_token text, p_id_staff_role_assignment bigint,
    p_ends_at timestamptz DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff.manage');
    UPDATE staff_role_assignments SET ends_at = greatest(coalesce(p_ends_at, now()), now(), starts_at)
    WHERE id_staff_role_assignment = p_id_staff_role_assignment AND (ends_at IS NULL OR ends_at > now());
    IF NOT FOUND THEN
        PERFORM raise_rule('role_open', 'the role assignment has already ended');
    END IF;
END $$;

-- Sets a staff member's last day and ends their roles after it.
CREATE PROCEDURE end_employment(p_token text, p_id_staff_member bigint, p_employed_until date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff.manage');
    PERFORM require_today_or_later(p_employed_until);
    UPDATE staff_role_assignments SET ends_at = greatest(starts_at, (p_employed_until + 1)::timestamptz)
    WHERE id_staff_member = p_id_staff_member
        AND (ends_at IS NULL OR ends_at > (p_employed_until + 1)::timestamptz);
    UPDATE staff_members SET employed_until = p_employed_until WHERE id_staff_member = p_id_staff_member;
END $$;

-- Records a payment to a staff member, keeping a copy of their bank account.
CREATE PROCEDURE add_staff_payment(p_token text, p_id_staff_member bigint, p_amount numeric,
                                   p_id_currency character(3), p_paid_on date,
                                   INOUT p_id_staff_payment bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff.pay');
    INSERT INTO staff_payments (id_staff_member, amount, id_currency, paid_on, account_number)
    SELECT p_id_staff_member, p_amount, p_id_currency, p_paid_on, bank_account_number
    FROM staff_members WHERE id_staff_member = p_id_staff_member
    RETURNING id_staff_payment INTO p_id_staff_payment;
END $$;

-- Changes a floor's number.
CREATE PROCEDURE change_floor(p_token text, p_id_floor bigint, p_floor_number integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'building.manage',
                                     (SELECT id_building FROM floors WHERE id_floor = p_id_floor));
    UPDATE floors SET floor_number = p_floor_number WHERE id_floor = p_id_floor;
END $$;

-- Changes a room's number.
CREATE PROCEDURE change_room(p_token text, p_id_room bigint, p_room_number text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'space.manage',
        (SELECT f.id_building FROM rooms r
        JOIN floors f ON f.id_floor = r.id_floor WHERE r.id_room = p_id_room));
    UPDATE rooms SET room_number = p_room_number WHERE id_room = p_id_room;
END $$;

-- Sets where a floor, room or space sits on the building plan, and the outline image of a floor or room.
CREATE PROCEDURE set_layout(p_token text, p_kind text, p_id bigint, p_center_x numeric, p_center_y numeric,
                            p_outline_url text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
    v_outline bigint;
BEGIN
    IF p_outline_url IS NOT NULL THEN
        IF p_kind = 'space' THEN
            PERFORM raise_rule('outline_place', 'only floors and rooms link to an outline');
        END IF;
        INSERT INTO outlines (url) VALUES (btrim(p_outline_url)) ON CONFLICT (url) DO NOTHING;
        v_outline := (SELECT id_outline FROM outlines WHERE url = btrim(p_outline_url));
    END IF;
    CASE p_kind
        WHEN 'floor' THEN
            PERFORM require_staff_permission(v_staff, 'layout.manage',
                                             (SELECT id_building FROM floors WHERE id_floor = p_id));
            UPDATE floors SET center_x = p_center_x, center_y = p_center_y,
                id_outline = v_outline WHERE id_floor = p_id;
        WHEN 'room' THEN
            PERFORM require_staff_permission(v_staff, 'layout.manage', (SELECT f.id_building FROM rooms r
                JOIN floors f ON f.id_floor = r.id_floor WHERE r.id_room = p_id));
            UPDATE rooms SET center_x = p_center_x, center_y = p_center_y,
                id_outline = v_outline WHERE id_room = p_id;
        WHEN 'space' THEN
            PERFORM require_staff_permission(v_staff, 'layout.manage', space_building(p_id));
            UPDATE spaces SET center_x = p_center_x, center_y = p_center_y WHERE id_space = p_id;
        ELSE
            PERFORM raise_rule('place_kind', 'a layout belongs to a floor, room or space');
    END CASE;
    IF NOT FOUND THEN
        PERFORM raise_rule('place_exists', format('there is no %s %s', p_kind, p_id));
    END IF;
END $$;

-- Renames a space type and changes its description.
CREATE PROCEDURE change_space_type(p_token text, p_id_space_type bigint, p_name text, p_description text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'space_type.manage');
    UPDATE space_types SET name = p_name, description = p_description WHERE id_space_type = p_id_space_type;
END $$;

-- Removes a closed day that hasn't happened yet.
CREATE PROCEDURE remove_closed_day(p_token text, p_id_building bigint, p_closed_on date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'building.manage', p_id_building);
    IF p_closed_on <= current_date THEN
        PERFORM raise_rule('planned_only', 'only a closed day that is still ahead can be removed');
    END IF;
    DELETE FROM closed_days WHERE id_building = p_id_building AND closed_on = p_closed_on;
    IF NOT FOUND THEN
        PERFORM raise_rule('planned_only', format('building %s is not closed on %s', p_id_building,
            p_closed_on));
    END IF;
END $$;

-- Refuses when there was no planned value to remove.
CREATE FUNCTION require_removed(p_found boolean) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    IF NOT p_found THEN
        PERFORM raise_rule('planned_only', 'there is no such planned value');
    END IF;
END $$;

-- Removes a space token cost that hasn't started yet.
CREATE PROCEDURE remove_planned_space_token_cost(p_token text, p_id_space bigint, p_valid_from date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'space.price', space_building(p_id_space));
    DELETE FROM space_token_costs WHERE id_space = p_id_space AND valid_from = p_valid_from;
    PERFORM require_removed(FOUND);
END $$;

-- Removes a tier price that hasn't started yet.
CREATE PROCEDURE remove_planned_tier_price(p_token text, p_id_tier bigint, p_id_currency character(3),
                                           p_valid_from date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'price.manage');
    DELETE FROM tier_prices WHERE id_tier = p_id_tier AND id_currency = p_id_currency
        AND valid_from = p_valid_from;
    PERFORM require_removed(FOUND);
END $$;

-- Removes a token price that hasn't started yet.
CREATE PROCEDURE remove_planned_token_price(p_token text, p_id_currency character(3), p_valid_from date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'price.manage');
    DELETE FROM token_prices WHERE id_currency = p_id_currency AND valid_from = p_valid_from;
    PERFORM require_removed(FOUND);
END $$;

-- Removes a tier allowance that hasn't started yet.
CREATE PROCEDURE remove_planned_tier_allowance(p_token text, p_id_tier bigint, p_valid_from date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'tier.manage');
    DELETE FROM tier_allowances WHERE id_tier = p_id_tier AND valid_from = p_valid_from;
    PERFORM require_removed(FOUND);
END $$;

-- Removes opening hours that haven't started yet.
CREATE PROCEDURE remove_planned_opening_hours(p_token text, p_id_building bigint, p_weekday integer,
                                              p_valid_from date)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'building.manage', p_id_building);
    DELETE FROM opening_hours WHERE id_building = p_id_building AND weekday = p_weekday
        AND valid_from = p_valid_from;
    PERFORM require_removed(FOUND);
END $$;

-- Renames a tier and moves it to another position in the list.
CREATE PROCEDURE change_tier_details(p_token text, p_id_tier bigint, p_name text, p_position integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_old integer := (SELECT position FROM tiers WHERE id_tier = p_id_tier);
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'tier.manage');
    IF v_old IS NULL OR p_position NOT BETWEEN 1 AND (SELECT count(*) FROM tiers) THEN
        PERFORM raise_rule('tier_position', 'a tier moves to a position between 1 and the number of tiers');
    END IF;
    SET CONSTRAINTS uq_tier_position DEFERRED;
    UPDATE tiers SET position = position + 1 WHERE position >= p_position AND position < v_old;
    UPDATE tiers SET position = position - 1 WHERE position > v_old AND position <= p_position;
    UPDATE tiers SET name = p_name, position = p_position WHERE id_tier = p_id_tier;
    SET CONSTRAINTS uq_tier_position IMMEDIATE;
END $$;

-- Changes a staff member's details: name, email, contact data, bank account and payroll info.
CREATE PROCEDURE change_staff_member(p_token text, p_id_staff_member bigint, p_name text, p_email text,
                                     p_contact_data text, p_bank_account_number bytea, p_payroll_info text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff.manage');
    UPDATE staff_members SET name = p_name, email = btrim(p_email), contact_data = p_contact_data,
           bank_account_number = p_bank_account_number, payroll_info = p_payroll_info
    WHERE id_staff_member = p_id_staff_member;
END $$;

-- Adds a staff role, optionally inheriting another role's permissions.
CREATE PROCEDURE add_staff_role(p_token text, p_name text, p_id_inherits_from_staff_role bigint,
                                INOUT p_id_staff_role bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff_role.manage');
    INSERT INTO staff_roles (name, id_inherits_from_staff_role) VALUES (p_name, p_id_inherits_from_staff_role)
    RETURNING id_staff_role INTO p_id_staff_role;
END $$;

-- Renames a staff role or changes what it inherits; system admin keeps its name.
CREATE PROCEDURE change_staff_role(p_token text, p_id_staff_role bigint, p_name text,
                                   p_id_inherits_from_staff_role bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff_role.manage');
    IF p_id_staff_role = system_admin_role() AND p_name <> 'system admin' THEN
        PERFORM raise_rule('role_name_kept', 'the system admin role keeps its name');
    END IF;
    UPDATE staff_roles SET name = p_name, id_inherits_from_staff_role = p_id_inherits_from_staff_role
    WHERE id_staff_role = p_id_staff_role;
END $$;

-- Gives a staff permission to a role or takes it away; system admin always keeps everything.
CREATE PROCEDURE set_staff_role_permission(p_token text, p_id_staff_role bigint, p_code text,
    p_granted boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_permission bigint := (SELECT id_staff_permission FROM staff_permissions WHERE code = p_code);
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'staff_role.manage');
    IF v_permission IS NULL THEN
        PERFORM raise_rule('permission_exists', format('there is no staff permission %s', p_code));
    END IF;
    IF NOT p_granted AND p_id_staff_role = system_admin_role() THEN
        PERFORM raise_rule('admin_has_every_permission', 'the system admin role keeps every permission');
    END IF;
    IF p_granted THEN
        INSERT INTO staff_role_permissions (id_staff_role, id_staff_permission) VALUES (p_id_staff_role,
            v_permission)
        ON CONFLICT DO NOTHING;
    ELSE
        DELETE FROM staff_role_permissions WHERE id_staff_role = p_id_staff_role
            AND id_staff_permission = v_permission;
    END IF;
END $$;

-- Adds a company role, optionally inheriting another role's permissions.
CREATE PROCEDURE add_company_role(p_token text, p_name text, p_id_inherits_from_company_role bigint,
                                  INOUT p_id_company_role bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'company_role.manage');
    INSERT INTO company_roles (name, id_inherits_from_company_role) VALUES (p_name,
        p_id_inherits_from_company_role)
    RETURNING id_company_role INTO p_id_company_role;
END $$;

-- Renames a company role or changes what it inherits; owner and employee keep their names.
CREATE PROCEDURE change_company_role(p_token text, p_id_company_role bigint, p_name text,
                                     p_id_inherits_from_company_role bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'company_role.manage');
    IF (SELECT name FROM company_roles WHERE id_company_role = p_id_company_role) IN ('owner', 'employee')
       AND p_name IS DISTINCT FROM (SELECT name FROM company_roles
           WHERE id_company_role = p_id_company_role) THEN
        PERFORM raise_rule('role_name_kept', 'the owner and employee roles keep their names');
    END IF;
    UPDATE company_roles SET name = p_name, id_inherits_from_company_role = p_id_inherits_from_company_role
    WHERE id_company_role = p_id_company_role;
END $$;

-- Gives a company permission to a company role or takes it away.
CREATE PROCEDURE set_company_role_permission(p_token text, p_id_company_role bigint, p_code text,
    p_granted boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_permission bigint := (SELECT id_company_permission FROM company_permissions WHERE code = p_code);
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'company_role.manage');
    IF v_permission IS NULL THEN
        PERFORM raise_rule('permission_exists', format('there is no company permission %s', p_code));
    END IF;
    IF p_granted THEN
        INSERT INTO company_role_permissions (id_company_role, id_company_permission)
        VALUES (p_id_company_role, v_permission) ON CONFLICT DO NOTHING;
    ELSE
        DELETE FROM company_role_permissions
        WHERE id_company_role = p_id_company_role AND id_company_permission = v_permission;
    END IF;
END $$;

-- Ends every subscription still running on a retired tier or currency at the end of its paid period.
CREATE PROCEDURE end_grandfathered_subscriptions(p_token text, p_id_tier bigint, p_id_currency character(3),
                                                 INOUT p_ended integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
    v_sub subscriptions%ROWTYPE;
BEGIN
    IF num_nonnulls(p_id_tier, p_id_currency) <> 1 THEN
        PERFORM raise_rule('grandfathered_kind', 'name either a retired tier or a retired currency');
    END IF;
    IF p_id_tier IS NOT NULL THEN
        PERFORM require_staff_permission(v_staff, 'tier.manage');
        IF coalesce((SELECT retired_on FROM tiers WHERE id_tier = p_id_tier) > current_date, true) THEN
            PERFORM raise_rule('grandfathered_kind', format('tier %s is not retired', p_id_tier));
        END IF;
    ELSE
        PERFORM require_staff_permission(v_staff, 'currency.manage');
        IF coalesce((SELECT retired_on FROM currencies WHERE id_currency = p_id_currency) > current_date,
            true) THEN
            PERFORM raise_rule('grandfathered_kind', format('currency %s is not retired', p_id_currency));
        END IF;
    END IF;
    p_ended := 0;
    FOR v_sub IN
        SELECT * FROM subscriptions
        WHERE starts_at <= now() AND ends_at IS NULL
          AND (id_tier = p_id_tier OR id_currency = p_id_currency)
        ORDER BY id_client
    LOOP
        PERFORM lock_client(v_sub.id_client);
        UPDATE subscriptions
        SET ends_at = greatest(now(), coalesce((SELECT max(starts_at) FROM subscription_periods
                                                WHERE id_subscription = v_sub.id_subscription)
                                               + v_sub.period_length, now())),
            end_reason = CASE WHEN p_id_tier IS NOT NULL THEN 'tier_retired'::subscription_end_reason
                              ELSE 'currency_retired' END
        WHERE id_subscription = v_sub.id_subscription AND ends_at IS NULL;
        p_ended := p_ended + 1;
    END LOOP;
END $$;

-- Does the blocking itself: marks the client blocked, cancels their bookings without a return, ends what is
-- running and logs them out.
CREATE FUNCTION block_client_now(p_id_staff_member bigint, p_id_client bigint, p_cause text) RETURNS void
LANGUAGE plpgsql SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := (SELECT id_user_account FROM user_accounts WHERE id_client = p_id_client);
BEGIN
    IF v_user IS NOT NULL THEN
        UPDATE user_accounts SET status = 'blocked' WHERE id_user_account = v_user AND status <> 'blocked';
    ELSE
        UPDATE companies SET status = 'blocked' WHERE id_client = p_id_client AND status <> 'blocked';
    END IF;
    IF NOT FOUND THEN
        PERFORM raise_rule('client_blockable', format('client %s is already blocked or unknown',
            p_id_client));
    END IF;
    INSERT INTO block_records (id_staff_member, id_client, action, cause)
    VALUES (p_id_staff_member, p_id_client, 'block', p_cause);
    UPDATE single_reservations s SET status = 'cancelled', cancelled_at = now(),
        cancel_reason = 'client blocked',
           id_cancelled_by_staff_member = p_id_staff_member
    FROM reservations r
    WHERE r.id_reservation = s.id_reservation AND r.id_client = p_id_client
      AND s.status IN ('confirmed', 'unpaid') AND s.ends_at > now();
    UPDATE periodic_reservations p SET status = 'ended', ends_on = greatest(p.starts_on, current_date)
    FROM reservations r
    WHERE r.id_reservation = p.id_reservation AND r.id_client = p_id_client AND p.status <> 'ended';
    UPDATE subscriptions SET ends_at = now(), end_reason = 'client_blocked'
    WHERE id_client = p_id_client AND starts_at <= now() AND (ends_at IS NULL OR ends_at > now());
    UPDATE payments SET status = 'failed' WHERE status = 'pending'
        AND payment_client(id_payment) = p_id_client;
    IF v_user IS NOT NULL THEN
        UPDATE user_sessions SET revoked_at = now() WHERE id_user_account = v_user AND revoked_at IS NULL;
        UPDATE access_tokens SET revoked_at = now() WHERE id_user_account = v_user AND revoked_at IS NULL;
    END IF;
END $$;

-- Returns the client to block plus every company that would be left with only blocked owners, so they are
-- blocked too.
CREATE FUNCTION clients_to_block(p_id_client bigint) RETURNS bigint[]
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT ARRAY[p_id_client] || coalesce(array_agg(c.id_client ORDER BY c.id_client), '{}')
    FROM companies c
    WHERE c.status = 'active'
      AND EXISTS (SELECT 1 FROM memberships m JOIN user_accounts u ON u.id_user_account = m.id_user_account
                  WHERE m.id_company = c.id_company AND u.id_client = p_id_client
                    AND membership_current(m.id_membership, current_date)
                    AND membership_role_at(m.id_membership, now()) = owner_role())
      AND NOT EXISTS (SELECT 1 FROM memberships m
          JOIN user_accounts u ON u.id_user_account = m.id_user_account
                      WHERE m.id_company = c.id_company AND u.status = 'active' AND u.id_client <> p_id_client
                        AND membership_current(m.id_membership, current_date)
                        AND membership_role_at(m.id_membership, now()) = owner_role());
$$;

-- Blocks a user or company at once, together with the companies they are the last unblocked owner of.
CREATE PROCEDURE block_client(p_token text, p_id_client bigint, p_cause text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
    v_clients bigint[];
    v_client bigint;
BEGIN
    PERFORM require_staff_permission(v_staff, 'client.block');
    v_clients := clients_to_block(p_id_client);
    PERFORM lock_spaces(ARRAY(SELECT DISTINCT unnest(client_spaces(c)) FROM unnest(v_clients) c));
    FOR v_client IN SELECT c FROM unnest(v_clients) c ORDER BY c LOOP
        PERFORM lock_client_periods(v_client);
    END LOOP;
    PERFORM 1 FROM clients WHERE id_client = ANY (v_clients) ORDER BY id_client FOR UPDATE;
    FOREACH v_client IN ARRAY v_clients LOOP
        PERFORM block_client_now(v_staff, v_client,
                                 CASE WHEN v_client = p_id_client THEN p_cause ELSE 'all owners blocked' END);
    END LOOP;
END $$;

-- Unblocks a user or company; nothing that was cancelled comes back.
CREATE PROCEDURE unblock_client(p_token text, p_id_client bigint, p_cause text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
BEGIN
    PERFORM require_staff_permission(v_staff, 'client.block');
    PERFORM lock_client(p_id_client);
    UPDATE user_accounts SET status = 'active' WHERE id_client = p_id_client AND status = 'blocked';
    IF NOT FOUND THEN
        UPDATE companies SET status = 'active' WHERE id_client = p_id_client AND status = 'blocked';
    END IF;
    IF NOT FOUND THEN
        PERFORM raise_rule('client_blocked', format('client %s isn''t blocked', p_id_client));
    END IF;
    INSERT INTO block_records (id_staff_member, id_client, action, cause)
    VALUES (v_staff, p_id_client, 'unblock', p_cause);
END $$;

-- Gives a company a new owner when all its owners are blocked; the old owners become employees.
CREATE PROCEDURE reassign_company_owner(p_token text, p_id_company bigint, p_id_new_owner_membership bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
BEGIN
    PERFORM require_staff_permission(v_staff, 'company_owner.reassign');
    PERFORM 1 FROM companies WHERE id_company = p_id_company FOR UPDATE;
    IF EXISTS (SELECT 1 FROM memberships m JOIN user_accounts u ON u.id_user_account = m.id_user_account
               WHERE m.id_company = p_id_company AND u.status = 'active'
                 AND membership_current(m.id_membership, current_date)
                 AND membership_role_at(m.id_membership, now()) = owner_role()) THEN
        PERFORM raise_rule('owners_blocked', 'staff reassign the owner only when every owner is blocked');
    END IF;
    IF NOT EXISTS (SELECT 1 FROM memberships m JOIN user_accounts u ON u.id_user_account = m.id_user_account
                   WHERE m.id_membership = p_id_new_owner_membership AND m.id_company = p_id_company
                     AND u.status = 'active' AND membership_current(m.id_membership, current_date)) THEN
        PERFORM raise_rule('current_member', 'the new owner is an active current member of the company');
    END IF;
    INSERT INTO membership_roles (id_membership, id_company_role, id_made_by_staff_member, effective_at)
    SELECT m.id_membership, company_role('employee'), v_staff, now() FROM memberships m
    WHERE m.id_company = p_id_company AND membership_current(m.id_membership, current_date)
      AND membership_role_at(m.id_membership, now()) = owner_role();
    INSERT INTO membership_roles (id_membership, id_company_role, id_made_by_staff_member, effective_at)
    VALUES (p_id_new_owner_membership, company_role('owner'), v_staff, now());
END $$;

-- Changes a setting's value.
CREATE PROCEDURE set_setting(p_token text, p_code text, p_value interval)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_staff_permission(start_staff_session(p_token), 'settings.manage');
    UPDATE settings SET value = p_value WHERE code = p_code;
    IF NOT FOUND THEN
        PERFORM raise_rule('setting_exists', format('there is no setting %s', p_code));
    END IF;
END $$;

COMMIT;