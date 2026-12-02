# Read functions

The backend reads only through these functions; it has no rights on tables, sequences or helper functions. The catalog reads at the top take no session token, because places, opening hours and prices are public; building reads use the building's local date. Every other read takes the user or staff session token like the procedures.

Source: `read_functions.sql`.

## list_buildings

Buildings not yet retired on their local date, with their address and time zone.

```sql
FUNCTION list_buildings()
-- returns TABLE(id_building bigint, name text, address text, time_zone text, description text, retired_on date)
```

- Who: anyone (no session)
- Returns: rows

## building_layout

Floors, rooms and spaces of a building that aren't retired on the building's local date, with outlines, center positions, space type, capacity and the token cost per minute a booking made now costs. A floor or room with nothing in it still shows, with empty space columns; retired_on is the nearest planned retirement.

```sql
FUNCTION building_layout(
    p_id_building bigint
)
-- returns TABLE(id_floor bigint, floor_number integer, floor_outline text, floor_x numeric, floor_y numeric, id_room bigint, room_number text, room_outline text, room_x numeric, room_y numeric, id_space bigint, space_name text, id_space_type bigint, space_type text, capacity integer, description text, space_x numeric, space_y numeric, tokens_per_minute integer, retired_on date)
```

- Who: anyone (no session)
- Returns: rows

## list_space_types

Space types that aren't retired.

```sql
FUNCTION list_space_types()
-- returns TABLE(id_space_type bigint, name text, description text, retired_on date)
```

- Who: anyone (no session)
- Returns: rows

## opening_hours_of

Opening hours valid on p_on, one row per weekday (1 Monday to 7 Sunday); a missing weekday is closed. Without p_on, today in the building's time zone.

```sql
FUNCTION opening_hours_of(
    p_id_building bigint,
    p_on date DEFAULT NULL
)
-- returns TABLE(weekday smallint, opens_at time without time zone, closes_at time without time zone, valid_from date)
```

- Who: anyone (no session)
- Returns: rows

## closed_days_of

Closed days from today on (the building's local date), with their reason.

```sql
FUNCTION closed_days_of(
    p_id_building bigint
)
-- returns TABLE(closed_on date, reason text)
```

- Who: anyone (no session)
- Returns: rows

## out_of_order_spaces

Out-of-order periods of a building's spaces that haven't ended; an empty end means until further notice.

```sql
FUNCTION out_of_order_spaces(
    p_id_building bigint
)
-- returns TABLE(id_out_of_order_period bigint, id_space bigint, space_name text, starts_at timestamptz, ends_at timestamptz, reason text)
```

- Who: anyone (no session)
- Returns: rows (id_out_of_order_period is what end_out_of_order takes)

## list_tiers

Every tier with its position, retirement date and allowance today, one row per currency that has a price for it today.

```sql
FUNCTION list_tiers()
-- returns TABLE(id_tier bigint, name text, tier_position integer, retired_on date, tokens integer, id_currency character, price numeric)
```

- Who: anyone (no session)
- Returns: rows

## list_currencies

Every currency with its retirement date and today's token price.

```sql
FUNCTION list_currencies()
-- returns TABLE(id_currency character, retired_on date, token_price numeric)
```

- Who: anyone (no session)
- Returns: rows

## list_company_roles

Company roles with the role they inherit from, their own permission codes and all codes including inherited ones.

```sql
FUNCTION list_company_roles()
-- returns TABLE(id_company_role bigint, name text, id_inherits_from_company_role bigint, own_permissions text[], all_permissions text[])
```

- Who: anyone (no session)
- Returns: rows (ids for invite_member and set_member_role)

## my_profile

The user's account and token balance.

```sql
FUNCTION my_profile(
    p_token text
)
-- returns TABLE(id_user_account bigint, id_client bigint, username text, full_name text, email text, phone_number text, status text, created_at timestamptz, token_balance integer)
```

- Who: the user
- Returns: one row
- Refused with: valid_session, account_may_act

## my_companies

Companies the user is a current member of, with the membership and its role.

```sql
FUNCTION my_companies(
    p_token text
)
-- returns TABLE(id_company bigint, name text, status text, id_membership bigint, role text, joined_on date)
```

- Who: the user
- Returns: rows

## my_invitations

Pending invitations sent to the user.

```sql
FUNCTION my_invitations(
    p_token text
)
-- returns TABLE(id_invitation bigint, id_company bigint, company_name text, role text, sender_username text, sent_at timestamptz)
```

- Who: the user
- Returns: rows (id_invitation for answer_invitation)

## company_invitations

Every invitation the company has sent, newest first.

```sql
FUNCTION company_invitations(
    p_token text,
    p_id_company bigint
)
-- returns TABLE(id_invitation bigint, id_recipient_user_account bigint, recipient_username text, recipient_full_name text, role text, status text, sent_at timestamptz, answered_at timestamptz)
```

- Who: company: member.invite
- Returns: rows
- Refused with: company_permission

## company_members

Current members with their roles.

```sql
FUNCTION company_members(
    p_token text,
    p_id_company bigint
)
-- returns TABLE(id_membership bigint, id_user_account bigint, username text, full_name text, role text, joined_on date)
```

- Who: current member
- Returns: rows
- Refused with: current_member

## my_reservations

Lists the client's single reservations, repeats included, newest first.

```sql
FUNCTION my_reservations(
    p_token text,
    p_id_company bigint DEFAULT NULL
)
-- returns TABLE(id_single_reservation bigint, id_reservation bigint, id_periodic_reservation bigint, id_space bigint, space_name text, starts_at timestamptz, ends_at timestamptz, status text, token_cost integer)
```

- Who: the user, or a current member for a company
- Returns: rows (id_reservation for grant_access)
- Refused with: current_member

## my_periodic_reservations

Periodic reservations, newest first.

```sql
FUNCTION my_periodic_reservations(
    p_token text,
    p_id_company bigint DEFAULT NULL
)
-- returns TABLE(id_periodic_reservation bigint, id_reservation bigint, id_space bigint, space_name text, weekday smallint, start_time time without time zone, end_time time without time zone, starts_on date, ends_on date, status text)
```

- Who: the user, or a current member for a company
- Returns: rows (id_reservation for grant_access)
- Refused with: current_member

## find_free_spaces

Spaces of a building that are free for the whole time, with their token cost.

```sql
FUNCTION find_free_spaces(
    p_token text,
    p_id_building bigint,
    p_starts_at timestamptz,
    p_ends_at timestamptz
)
-- returns TABLE(id_space bigint, space_name text, space_type text, capacity integer, token_cost integer)
```

- Who: active user
- Returns: rows

## my_balance

Token balance, tier, allowance left, end of the current period and of the subscription.

```sql
FUNCTION my_balance(
    p_token text,
    p_id_company bigint DEFAULT NULL
)
-- returns TABLE(token_balance integer, tier text, allowance_left integer, period_ends_at timestamptz, subscription_ends_at timestamptz)
```

- Who: the user, or company: balance.view
- Returns: one row
- Refused with: company_permission

## my_subscriptions

Subscriptions, newest first, with the payment method and, for the running one, the current period and its allowance left.

```sql
FUNCTION my_subscriptions(
    p_token text,
    p_id_company bigint DEFAULT NULL
)
-- returns TABLE(id_subscription bigint, id_tier bigint, tier text, id_currency character, starts_at timestamptz, ends_at timestamptz, end_reason text, id_payment_method bigint, card_last4 text, period_starts_at timestamptz, allowance_left integer)
```

- Who: the user, or company: subscription.manage
- Returns: rows
- Refused with: company_permission

## my_payments

Every payment with what it pays for and its invoice, newest first.

```sql
FUNCTION my_payments(
    p_token text,
    p_id_company bigint DEFAULT NULL
)
-- returns TABLE(id_payment bigint, amount numeric, id_currency character, status text, due_on date, paid_on date, pays_for text, token_count integer, id_subscription bigint, period_starts_at timestamptz, id_invoice bigint)
```

- Who: the user, or company: balance.view
- Returns: rows
- Refused with: company_permission

## my_unpaid_payments

Pending payments past their due date.

```sql
FUNCTION my_unpaid_payments(
    p_token text,
    p_id_company bigint DEFAULT NULL
)
-- returns TABLE(id_payment bigint, amount numeric, id_currency character, due_on date, pays_for text)
```

- Who: the user, or company: balance.view
- Returns: rows
- Refused with: company_permission

## my_payment_methods

Saved payment methods with the provider's reference the backend charges.

```sql
FUNCTION my_payment_methods(
    p_token text,
    p_id_company bigint DEFAULT NULL
)
-- returns TABLE(id_payment_method bigint, provider_reference text, card_last4 text)
```

- Who: the user, or company: subscription.manage
- Returns: rows
- Refused with: company_permission

## my_invoices

Invoices, one row per payment on them, newest first.

```sql
FUNCTION my_invoices(
    p_token text,
    p_id_company bigint DEFAULT NULL
)
-- returns TABLE(id_invoice bigint, invoice_number text, issued_at timestamptz, billing_data_copy text, id_payment bigint, amount numeric, id_currency character)
```

- Who: the user, or company: balance.view
- Returns: rows
- Refused with: company_permission

## my_requests

Requests the user asked a company for (reservation or access) and their answers.

```sql
FUNCTION my_requests(
    p_token text
)
-- returns TABLE(id_request bigint, id_company bigint, company_name text, id_asker_user_account bigint, asker_username text, kind text, id_space bigint, space_name text, starts_at timestamptz, ends_at timestamptz, id_user_account bigint, id_user_group bigint, status text, decided_at timestamptz, response_message text)
```

- Who: the user
- Returns: rows

## company_requests

The company's requests, pending by default; pass NULL for every status.

```sql
FUNCTION company_requests(
    p_token text,
    p_id_company bigint,
    p_status text DEFAULT 'pending'
)
-- returns TABLE(id_request bigint, id_company bigint, company_name text, id_asker_user_account bigint, asker_username text, kind text, id_space bigint, space_name text, starts_at timestamptz, ends_at timestamptz, id_user_account bigint, id_user_group bigint, status text, decided_at timestamptz, response_message text)
```

- Who: company: request.decide
- Returns: rows (id_request for decide_request)
- Refused with: company_permission

## company_groups

The company's groups with their current members; an empty group shows once with empty member columns.

```sql
FUNCTION company_groups(
    p_token text,
    p_id_company bigint
)
-- returns TABLE(id_user_group bigint, group_name text, created_on date, id_group_membership bigint, id_user_account bigint, username text, starts_on date)
```

- Who: current member
- Returns: rows (ids for add_group_member, remove_group_member, request_access)
- Refused with: current_member

## reservation_access

Access grants on a reservation, revoked ones included, with the reservation's status and whether the grant still lets anyone in (usable: not revoked, not over and a confirmed single of the reservation inside it).

```sql
FUNCTION reservation_access(
    p_token text,
    p_id_reservation bigint
)
-- returns TABLE(id_access_grant bigint, id_receiver_user_account bigint, receiver_username text, id_user_group bigint, group_name text, starts_at timestamptz, ends_at timestamptz, revoked_at timestamptz, from_request boolean, reservation_status text, usable boolean)
```

- Who: the reservation's user, or company: access.grant
- Returns: rows (id_access_grant for revoke_access)
- Refused with: own_reservation, company_permission

## my_access

Grants that let the user in, directly or through a group, that are still usable: not revoked, not over and with a confirmed single of the reservation inside them.

```sql
FUNCTION my_access(
    p_token text
)
-- returns TABLE(id_access_grant bigint, id_space bigint, space_name text, id_building bigint, building_name text, starts_at timestamptz, ends_at timestamptz)
```

- Who: the user
- Returns: rows

## staff_profile

The staff member's own details and current and future role assignments.

```sql
FUNCTION staff_profile(
    p_token text
)
-- returns TABLE(id_staff_member bigint, name text, email text, contact_data text, employed_from date, employed_until date, id_staff_role_assignment bigint, role text, id_building bigint, building_name text, starts_at timestamptz, ends_at timestamptz)
```

- Who: staff
- Returns: rows

## list_staff

Every staff member with current and future role assignments (no bank account or payroll data).

```sql
FUNCTION list_staff(
    p_token text
)
-- returns TABLE(id_staff_member bigint, name text, email text, contact_data text, employed_from date, employed_until date, id_staff_role_assignment bigint, role text, id_building bigint, building_name text, starts_at timestamptz, ends_at timestamptz)
```

- Who: staff: staff.manage
- Returns: rows (ids for assign_staff_role, end_staff_role, end_employment)
- Refused with: staff_permission

## list_staff_payments

Payments to one staff member, newest first.

```sql
FUNCTION list_staff_payments(
    p_token text,
    p_id_staff_member bigint
)
-- returns TABLE(id_staff_payment bigint, amount numeric, id_currency character, paid_on date)
```

- Who: staff: staff.pay
- Returns: rows
- Refused with: staff_permission

## list_staff_roles

Staff roles with the role they inherit from, their own permission codes and all codes including inherited ones.

```sql
FUNCTION list_staff_roles(
    p_token text
)
-- returns TABLE(id_staff_role bigint, name text, id_inherits_from_staff_role bigint, own_permissions text[], all_permissions text[])
```

- Who: staff
- Returns: rows

## list_staff_permissions

Every staff permission code and whether it is building level.

```sql
FUNCTION list_staff_permissions(
    p_token text
)
-- returns TABLE(id_staff_permission bigint, code text, description text, is_building_level boolean)
```

- Who: staff
- Returns: rows

## list_company_permissions

Every company permission code.

```sql
FUNCTION list_company_permissions(
    p_token text
)
-- returns TABLE(id_company_permission bigint, code text, description text)
```

- Who: staff
- Returns: rows (codes for set_company_role_permission)

## list_settings

Every setting with its value and description.

```sql
FUNCTION list_settings(
    p_token text
)
-- returns TABLE(code text, value interval, description text)
```

- Who: staff
- Returns: rows

## planned_changes

Values that start after today: opening hours, space token costs, tier prices, tier allowances and token prices, by start date.

```sql
FUNCTION planned_changes(
    p_token text
)
-- returns TABLE(kind text, id_building bigint, id_space bigint, id_tier bigint, id_currency character, weekday smallint, valid_from date, value text)
```

- Who: staff
- Returns: rows (what the remove_planned_ procedures take)

## find_clients

Users and companies whose name, username or email contains the text, at most 50.

```sql
FUNCTION find_clients(
    p_token text,
    p_search text
)
-- returns TABLE(id_client bigint, kind text, id_user_account bigint, id_company bigint, name text, email text, status text, token_balance integer)
```

- Who: staff: client.block, invoice.issue or company_owner.reassign
- Returns: rows (id_client for block_client and issue_invoice, id_company for reassign_company_owner)
- Refused with: staff_permission

## client_payments

Every payment of a client with its invoice.

```sql
FUNCTION client_payments(
    p_token text,
    p_id_client bigint
)
-- returns TABLE(id_payment bigint, amount numeric, id_currency character, status text, due_on date, paid_on date, pays_for text, token_count integer, id_subscription bigint, period_starts_at timestamptz, id_invoice bigint)
```

- Who: staff: invoice.issue
- Returns: rows (ids for issue_invoice)
- Refused with: staff_permission

## client_unpaid_payments

Pending payments past their due date of any client.

```sql
FUNCTION client_unpaid_payments(
    p_token text,
    p_id_client bigint
)
-- returns TABLE(id_payment bigint, amount numeric, id_currency character, due_on date, pays_for text)
```

- Who: staff: invoice.issue
- Returns: rows
- Refused with: staff_permission

## staff_company_members

A company's current members with their roles and account status.

```sql
FUNCTION staff_company_members(
    p_token text,
    p_id_company bigint
)
-- returns TABLE(id_membership bigint, id_user_account bigint, username text, full_name text, role text, joined_on date, account_status text)
```

- Who: staff: company_owner.reassign
- Returns: rows (id_membership for reassign_company_owner)
- Refused with: staff_permission

## building_reservations

Single reservations in a building that overlap the time range, with their client.

```sql
FUNCTION building_reservations(
    p_token text,
    p_id_building bigint,
    p_from timestamptz,
    p_to timestamptz
)
-- returns TABLE(id_single_reservation bigint, id_reservation bigint, id_periodic_reservation bigint, id_client bigint, client_name text, id_space bigint, space_name text, starts_at timestamptz, ends_at timestamptz, status text)
```

- Who: staff: reservation.cancel in that building
- Returns: rows (id_single_reservation for staff_cancel_single)
- Refused with: staff_permission

## entry_log

Door entries in a building in the time range, with the user or staff member.

```sql
FUNCTION entry_log(
    p_token text,
    p_id_building bigint,
    p_from timestamptz,
    p_to timestamptz
)
-- returns TABLE(id_entry_log bigint, occurred_at timestamptz, direction text, id_space bigint, space_name text, id_user_account bigint, id_staff_member bigint, person text)
```

- Who: staff: building.manage in that building
- Returns: rows
- Refused with: staff_permission

## change_history_of

Change history of one table, newest first, optionally of one record (p_key is matched as part of the key), at most p_limit rows (1 to 1000). Password hashes, bank account numbers and payroll data are left out.

```sql
FUNCTION change_history_of(
    p_token text,
    p_table text,
    p_key jsonb DEFAULT NULL,
    p_limit integer DEFAULT 100
)
-- returns TABLE(id_change_history_entry bigint, changed_at timestamptz, changed_table text, changed_record_key jsonb, old_value jsonb, new_value jsonb, id_user_account bigint, id_staff_member bigint)
```

- Who: staff: history.view
- Returns: rows
- Refused with: staff_permission

## schema_version

The highest version in schema_versions, the structure the database is at now. Migration scripts check it before they change anything.

```sql
FUNCTION schema_version()
-- returns integer
```

- Who: the backend and migration scripts
- Returns: a number
