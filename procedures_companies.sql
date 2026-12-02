BEGIN TRANSACTION;

-- Creates a company with its client row and makes the caller its owner.
CREATE PROCEDURE create_company(p_token text, p_name text, p_billing_data text, p_email text,
    p_phone_number text,
                                INOUT p_id_company bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_id_client bigint;
    v_id_membership bigint;
BEGIN
    INSERT INTO clients DEFAULT VALUES RETURNING id_client INTO v_id_client;
    INSERT INTO companies (id_client, name, billing_data, email, phone_number)
    VALUES (v_id_client, p_name, p_billing_data, btrim(p_email),
        p_phone_number) RETURNING id_company INTO p_id_company;
    INSERT INTO memberships (id_user_account, id_company, joined_on)
    VALUES (v_user, p_id_company, current_date) RETURNING id_membership INTO v_id_membership;
    INSERT INTO membership_roles (id_membership, id_company_role, id_made_by_user_account, effective_at)
    VALUES (v_id_membership, company_role('owner'), v_user, now());
END $$;

-- Invites an active user account to a company with a given role; inviting someone above employee also needs
-- the right to assign managers.
CREATE PROCEDURE invite_member(p_token text, p_id_company bigint, p_email text, p_id_company_role bigint,
                               INOUT p_id_invitation bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_recipient bigint;
BEGIN
    PERFORM require_company_permission(v_user, p_id_company, 'member.invite');
    IF p_id_company_role <> company_role('employee') THEN
        PERFORM require_company_permission(v_user, p_id_company, 'manager.assign');
    END IF;
    v_recipient := (SELECT id_user_account FROM user_accounts
                    WHERE lower(btrim(email)) = lower(btrim(p_email)) AND status = 'active');
    IF v_recipient IS NULL THEN
        PERFORM raise_rule('invitee_active', 'only a verified, active user account can be invited');
    END IF;
    INSERT INTO invitations (id_company, id_sender_user_account, id_recipient_user_account, id_company_role)
    VALUES (p_id_company, v_user, v_recipient, p_id_company_role)
    RETURNING id_invitation INTO p_id_invitation;
END $$;

-- Accepts or declines an invitation; accepting makes the user a member with the invited role.
CREATE PROCEDURE answer_invitation(p_token text, p_id_invitation bigint, p_accept boolean)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_inv invitations%ROWTYPE;
    v_id_membership bigint;
BEGIN
    SELECT * INTO v_inv FROM invitations
    WHERE id_invitation = p_id_invitation AND status = 'pending' AND id_recipient_user_account = v_user
    FOR UPDATE;
    IF NOT FOUND THEN
        PERFORM raise_rule('own_invitation', 'there is no pending invitation for this user');
    END IF;
    UPDATE invitations SET status = CASE WHEN p_accept THEN 'accepted'::invitation_status ELSE 'declined' END,
           answered_at = now()
    WHERE id_invitation = p_id_invitation;
    IF p_accept THEN
        INSERT INTO memberships (id_user_account, id_company, joined_on)
        VALUES (v_user, v_inv.id_company, current_date) RETURNING id_membership INTO v_id_membership;
        INSERT INTO membership_roles (id_membership, id_company_role, id_made_by_user_account, effective_at)
        VALUES (v_id_membership, v_inv.id_company_role, v_inv.id_sender_user_account, now());
    END IF;
END $$;

-- Removes someone from a company today, with their groups, the grants they got from the company and their
-- pending requests. An owner has to hand over ownership first.
CREATE PROCEDURE remove_member(p_token text, p_id_membership bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_m memberships%ROWTYPE;
BEGIN
    SELECT * INTO v_m FROM memberships WHERE id_membership = p_id_membership FOR UPDATE;
    IF NOT FOUND OR NOT membership_current(p_id_membership, current_date) THEN
        PERFORM raise_rule('current_member', 'the membership isn''t current');
    END IF;
    PERFORM require_company_permission(v_user, v_m.id_company, 'member.remove');
    UPDATE memberships SET removed_on = current_date, id_removed_by_user_account = v_user
    WHERE id_membership = p_id_membership;
    UPDATE group_memberships gm SET ends_on = greatest(current_date, gm.starts_on)
    FROM user_groups g
    WHERE g.id_user_group = gm.id_user_group AND g.id_company = v_m.id_company
      AND gm.id_user_account = v_m.id_user_account AND (gm.ends_on IS NULL OR gm.ends_on > current_date);
    UPDATE access_grants a SET revoked_at = now()
    FROM reservations r
    WHERE r.id_reservation = a.id_reservation AND r.id_client = (SELECT id_client FROM companies
                                                                 WHERE id_company = v_m.id_company)
      AND a.id_receiver_user_account = v_m.id_user_account AND a.revoked_at IS NULL AND a.ends_at > now();
    UPDATE requests SET status = 'rejected', decided_at = now(), id_decider_user_account = v_user,
           response_message = 'the member was removed'
    WHERE id_receiver_company = v_m.id_company AND id_asker_user_account = v_m.id_user_account
      AND status = 'pending';
END $$;

-- Gives a member a different company role, but never owner; ownership only moves by transfer.
CREATE PROCEDURE set_member_role(p_token text, p_id_membership bigint, p_id_company_role bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_company bigint := (SELECT id_company FROM memberships WHERE id_membership = p_id_membership);
BEGIN
    PERFORM require_company_permission(v_user, v_company, 'manager.assign');
    IF p_id_company_role = company_role('owner') THEN
        PERFORM raise_rule('owner_by_transfer', 'the owner role is given with transfer_ownership');
    END IF;
    IF NOT membership_current(p_id_membership, current_date) THEN
        PERFORM raise_rule('current_member', 'the membership isn''t current');
    END IF;
    INSERT INTO membership_roles (id_membership, id_company_role, id_made_by_user_account, effective_at)
    VALUES (p_id_membership, p_id_company_role, v_user, now());
END $$;

-- Hands the owner role to another current member; the old owner becomes an employee.
CREATE PROCEDURE transfer_ownership(p_token text, p_id_company bigint, p_id_new_owner_membership bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_own bigint := current_membership(v_user, p_id_company);
BEGIN
    PERFORM require_company_permission(v_user, p_id_company, 'ownership.transfer');
    IF NOT EXISTS (SELECT 1 FROM memberships WHERE id_membership = p_id_new_owner_membership
                   AND id_company = p_id_company AND membership_current(id_membership, current_date))
       OR p_id_new_owner_membership = v_own THEN
        PERFORM raise_rule('current_member', 'the new owner is another current member of the company');
    END IF;
    INSERT INTO membership_roles (id_membership, id_company_role, id_made_by_user_account, effective_at)
    VALUES (p_id_new_owner_membership, company_role('owner'), v_user, now()),
           (v_own, company_role('employee'), v_user, now());
END $$;

-- Creates a named group of members inside a company.
CREATE PROCEDURE create_user_group(p_token text, p_id_company bigint, p_name text,
                                   INOUT p_id_user_group bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    PERFORM require_company_permission(v_user, p_id_company, 'group.manage');
    INSERT INTO user_groups (id_company, id_created_by_user_account, name, created_on)
    VALUES (p_id_company, v_user, p_name, current_date) RETURNING id_user_group INTO p_id_user_group;
END $$;

-- Adds a current company member to one of its groups.
CREATE PROCEDURE add_group_member(p_token text, p_id_user_group bigint, p_id_user_account bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    PERFORM require_company_permission(v_user, (SELECT id_company FROM user_groups
                                                WHERE id_user_group = p_id_user_group), 'group.manage');
    INSERT INTO group_memberships (id_user_group, id_user_account) VALUES (p_id_user_group,
        p_id_user_account);
END $$;

-- Takes someone out of a group from today.
CREATE PROCEDURE remove_group_member(p_token text, p_id_group_membership bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    PERFORM require_company_permission(v_user, (SELECT g.id_company FROM group_memberships gm
        JOIN user_groups g ON g.id_user_group = gm.id_user_group
        WHERE gm.id_group_membership = p_id_group_membership), 'group.manage');
    UPDATE group_memberships SET ends_on = greatest(current_date, starts_on)
    WHERE id_group_membership = p_id_group_membership AND (ends_on IS NULL OR ends_on > current_date);
END $$;

-- Lets a member ask their company to book a space; the booking rules are checked right away.
CREATE PROCEDURE request_reservation(p_token text, p_id_company bigint, p_id_space bigint,
                                     p_starts_at timestamptz, p_ends_at timestamptz,
                                     INOUT p_id_request bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
    v_problem record;
BEGIN
    IF current_membership(v_user, p_id_company) IS NULL
       OR (SELECT status FROM companies WHERE id_company = p_id_company) <> 'active' THEN
        PERFORM raise_rule('current_member', 'only a current member of an active company can ask');
    END IF;
    SELECT * INTO v_problem FROM booking_problem(p_id_space, p_starts_at, p_ends_at, NULL, NULL);
    IF v_problem.rule IS NOT NULL THEN
        PERFORM raise_rule(v_problem.rule, v_problem.detail);
    END IF;
    INSERT INTO requests (id_asker_user_account, id_receiver_company)
    VALUES (v_user, p_id_company) RETURNING id_request INTO p_id_request;
    INSERT INTO reservation_requests (id_request, id_space, starts_at, ends_at)
    VALUES (p_id_request, p_id_space, p_starts_at, p_ends_at);
END $$;

-- Finds the company's confirmed booking on a space that covers a whole time, the one an access request is
-- about.
CREATE FUNCTION company_reservation_covering(p_id_company bigint, p_id_space bigint,
                                             p_starts_at timestamptz, p_ends_at timestamptz) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public, pg_temp AS $$
    SELECT r.id_reservation FROM single_reservations s
        JOIN reservations r ON r.id_reservation = s.id_reservation
    WHERE r.id_client = (SELECT id_client FROM companies WHERE id_company = p_id_company)
      AND s.id_space = p_id_space AND s.status = 'confirmed'
      AND s.starts_at <= p_starts_at AND s.ends_at >= p_ends_at
    ORDER BY r.id_reservation LIMIT 1;
$$;

-- Lets a member ask for access to one of the company's bookings, for themselves or for a group they are in.
CREATE PROCEDURE request_access(p_token text, p_id_company bigint, p_id_space bigint,
                                p_starts_at timestamptz, p_ends_at timestamptz, p_id_user_group bigint,
                                INOUT p_id_request bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_user bigint := start_user_session(p_token);
BEGIN
    IF current_membership(v_user, p_id_company) IS NULL THEN
        PERFORM raise_rule('current_member', 'only a current member of the company can ask');
    END IF;
    IF p_id_user_group IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM group_memberships gm JOIN user_groups g ON g.id_user_group = gm.id_user_group
        WHERE gm.id_user_group = p_id_user_group AND g.id_company = p_id_company
            AND gm.id_user_account = v_user
          AND gm.starts_on <= current_date AND (gm.ends_on IS NULL OR gm.ends_on > current_date)) THEN
        PERFORM raise_rule('own_group', 'a member asks only for a group they belong to');
    END IF;
    IF company_reservation_covering(p_id_company, p_id_space, p_starts_at, p_ends_at) IS NULL THEN
        PERFORM raise_rule('company_holds_space', 'the company has no booking of that space for that time');
    END IF;
    INSERT INTO requests (id_asker_user_account, id_receiver_company)
    VALUES (v_user, p_id_company) RETURNING id_request INTO p_id_request;
    INSERT INTO access_requests (id_request, id_space, id_user_account, id_user_group, starts_at, ends_at)
    VALUES (p_id_request, p_id_space, CASE WHEN p_id_user_group IS NULL THEN v_user END, p_id_user_group,
            p_starts_at, p_ends_at);
END $$;

-- Changes a company's name, billing data, email and phone.
CREATE PROCEDURE change_company(p_token text, p_id_company bigint, p_name text, p_billing_data text,
    p_email text,
                                p_phone_number text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_company_permission(start_user_session(p_token), p_id_company, 'company.manage');
    UPDATE companies SET name = p_name, billing_data = p_billing_data, email = btrim(p_email),
           phone_number = p_phone_number
    WHERE id_company = p_id_company;
END $$;

-- Renames a company group.
CREATE PROCEDURE rename_user_group(p_token text, p_id_user_group bigint, p_name text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    PERFORM require_company_permission(start_user_session(p_token), (SELECT id_company FROM user_groups
                                                                     WHERE id_user_group = p_id_user_group),
                                       'group.manage');
    UPDATE user_groups SET name = p_name WHERE id_user_group = p_id_user_group;
END $$;

COMMIT;
