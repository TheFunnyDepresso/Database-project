# Read functions

Read functions return rows and take the session token like the procedures.

Source: `read_functions.sql`.

## my_reservations

Lists the client's single reservations, newest first.

```sql
FUNCTION my_reservations(
    p_token text,
    p_id_company bigint DEFAULT NULL
)
-- returns TABLE(id_single_reservation bigint, id_periodic_reservation bigint, id_space bigint, space_name text, starts_at timestamptz, ends_at timestamptz, status text, token_cost integer)
```

- Who: the user, or a current member for a company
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
