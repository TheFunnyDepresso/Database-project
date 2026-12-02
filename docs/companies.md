# Companies, members, groups and requests

Company owners and managers run their company through company permissions; every call takes the user session token.

Source: `procedures_companies.sql, procedures_bookings.sql`.

## create_company

Creates a company with its client row; the caller becomes its member with the owner role.

```sql
PROCEDURE create_company(
    IN p_token text,
    IN p_name text,
    IN p_billing_data text,
    IN p_email text,
    IN p_phone_number text,
    INOUT p_id_company bigint DEFAULT NULL
)
```

- Who: active user
- Returns: p_id_company
- Refused with: format or uniqueness errors

## change_company

Changes the company name, billing data, email and phone.

```sql
PROCEDURE change_company(
    IN p_token text,
    IN p_id_company bigint,
    IN p_name text,
    IN p_billing_data text,
    IN p_email text,
    IN p_phone_number text
)
```

- Who: company: company.manage

## invite_member

Invites a verified, active user account by email, naming the company role they will get.

```sql
PROCEDURE invite_member(
    IN p_token text,
    IN p_id_company bigint,
    IN p_email text,
    IN p_id_company_role bigint,
    INOUT p_id_invitation bigint DEFAULT NULL
)
```

- Who: company: member.invite (manager.assign too for a role above employee)
- Returns: p_id_invitation
- Refused with: invitee_active (no such active account), invitation_not_member, one pending invitation per user and company

## answer_invitation

Accepts or declines a pending invitation; accepting creates the membership with the invited role.

```sql
PROCEDURE answer_invitation(
    IN p_token text,
    IN p_id_invitation bigint,
    IN p_accept boolean
)
```

- Who: the invited user
- Refused with: own_invitation

## remove_member

Ends a membership today; ends their group memberships, revokes company grants to them and rejects their pending requests. An owner must hand over ownership first.

```sql
PROCEDURE remove_member(
    IN p_token text,
    IN p_id_membership bigint
)
```

- Who: company: member.remove
- Refused with: company_permission, one_owner_per_company

## set_member_role

Gives a member another company role (not owner; ownership moves only through transfer_ownership).

```sql
PROCEDURE set_member_role(
    IN p_token text,
    IN p_id_membership bigint,
    IN p_id_company_role bigint
)
```

- Who: company: manager.assign
- Refused with: owner_by_transfer, company_permission

## transfer_ownership

Gives the owner role to another current member; the old owner becomes an employee.

```sql
PROCEDURE transfer_ownership(
    IN p_token text,
    IN p_id_company bigint,
    IN p_id_new_owner_membership bigint
)
```

- Who: company: ownership.transfer
- Refused with: current_member, company_permission

## create_user_group

Creates a user group in the company.

```sql
PROCEDURE create_user_group(
    IN p_token text,
    IN p_id_company bigint,
    IN p_name text,
    INOUT p_id_user_group bigint DEFAULT NULL
)
```

- Who: company: group.manage
- Returns: p_id_user_group

## rename_user_group

Renames a group.

```sql
PROCEDURE rename_user_group(
    IN p_token text,
    IN p_id_user_group bigint,
    IN p_name text
)
```

- Who: company: group.manage

## add_group_member

Adds a current member to a group.

```sql
PROCEDURE add_group_member(
    IN p_token text,
    IN p_id_user_group bigint,
    IN p_id_user_account bigint
)
```

- Who: company: group.manage
- Refused with: group_member_in_company

## remove_group_member

Ends a group membership today.

```sql
PROCEDURE remove_group_member(
    IN p_token text,
    IN p_id_group_membership bigint
)
```

- Who: company: group.manage

## request_reservation

Asks the company to book a space; the booking rules are checked at once.

```sql
PROCEDURE request_reservation(
    IN p_token text,
    IN p_id_company bigint,
    IN p_id_space bigint,
    IN p_starts_at timestamptz,
    IN p_ends_at timestamptz,
    INOUT p_id_request bigint DEFAULT NULL
)
```

- Who: current member of an active company
- Returns: p_id_request
- Refused with: booking rules (no_booking_overlap, booking_within_hours, booking_in_future, space_not_retired and others)

## request_access

Asks for access to a company booking, for the member or for a group they belong to.

```sql
PROCEDURE request_access(
    IN p_token text,
    IN p_id_company bigint,
    IN p_id_space bigint,
    IN p_starts_at timestamptz,
    IN p_ends_at timestamptz,
    IN p_id_user_group bigint,
    INOUT p_id_request bigint DEFAULT NULL
)
```

- Who: current member
- Returns: p_id_request
- Refused with: company_holds_space, own_group

## decide_request

Grants or rejects a pending request. A granted reservation request books for the company; a granted access request creates an access grant inside the company booking.

```sql
PROCEDURE decide_request(
    IN p_token text,
    IN p_id_request bigint,
    IN p_grant boolean,
    IN p_message text DEFAULT NULL,
    INOUT p_id_created bigint DEFAULT NULL
)
```

- Who: company: request.decide
- Returns: p_id_created: the single reservation or access grant
- Refused with: request_pending, enough_tokens, company_holds_space
