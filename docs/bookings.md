# Bookings, access and doors

Single reservations, weekly (periodic) reservations, access grants and door entries. Every booking checks the booking rules first and then pays: allowance first, then bought tokens.

Source: `procedures_bookings.sql`.

## book_single

Books a space. Booking rules first, then the cost: allowance of the period of the start first, then bought tokens.

```sql
PROCEDURE book_single(
    IN p_token text,
    IN p_id_company bigint,
    IN p_id_space bigint,
    IN p_starts_at timestamptz,
    IN p_ends_at timestamptz,
    INOUT p_id_single_reservation bigint DEFAULT NULL
)
```

- Who: own client, or company: reservation.book_direct
- Returns: p_id_single_reservation
- Refused with: booking rules, enough_tokens (names the tokens to buy)

## change_single

Moves a confirmed single (not a repeat) until the booking change deadline (1 hour) before its start; the cost is worked out again.

```sql
PROCEDURE change_single(
    IN p_token text,
    IN p_id_single_reservation bigint,
    IN p_starts_at timestamptz,
    IN p_ends_at timestamptz
)
```

- Who: the client (company: reservation.book_direct)
- Refused with: change_deadline, single_changeable, booking rules, enough_tokens

## cancel_single

Cancels a confirmed or unpaid single until the booking change deadline; tokens and allowance come back in full.

```sql
PROCEDURE cancel_single(
    IN p_token text,
    IN p_id_single_reservation bigint,
    IN p_reason text DEFAULT NULL
)
```

- Who: the client (company: reservation.book_direct)
- Refused with: change_deadline, single_open, own_reservation

## staff_cancel_single

Cancels a single at any time with a full return.

```sql
PROCEDURE staff_cancel_single(
    IN p_token text,
    IN p_id_single_reservation bigint,
    IN p_reason text
)
```

- Who: staff: reservation.cancel in the space's building
- Refused with: single_open, staff_permission

## create_periodic

Creates a weekly reservation and creates and pays every repeat inside the repeat lead time (28 days) at once.

```sql
PROCEDURE create_periodic(
    IN p_token text,
    IN p_id_company bigint,
    IN p_id_space bigint,
    IN p_weekday integer,
    IN p_start_time time,
    IN p_end_time time,
    IN p_starts_on date,
    IN p_ends_on date,
    INOUT p_id_periodic_reservation bigint DEFAULT NULL
)
```

- Who: own client, or company: reservation.book_direct
- Returns: p_id_periodic_reservation
- Refused with: enough_tokens (names the tokens to buy), booking_in_future, booking rules

## end_periodic

Ends a periodic reservation: today or earlier ends it at once, a later date keeps it active until then (only earlier than an end already set). Repeats after the end are cancelled with a full return.

```sql
PROCEDURE end_periodic(
    IN p_token text,
    IN p_id_periodic_reservation bigint,
    IN p_ends_on date DEFAULT NULL
)
```

- Who: the client
- Refused with: periodic_open, periodic_end_earlier

## pay_overdue_repeat

Pays an unpaid repeat that hasn't started; the periodic reservation returns to active once no repeat is unpaid.

```sql
PROCEDURE pay_overdue_repeat(
    IN p_token text,
    IN p_id_single_reservation bigint
)
```

- Who: the client
- Refused with: unpaid_repeat, booking_in_future, enough_tokens

## grant_access

Gives a user (also a guest) or a company group access to a reservation for a time inside it.

```sql
PROCEDURE grant_access(
    IN p_token text,
    IN p_id_reservation bigint,
    IN p_id_receiver_user_account bigint,
    IN p_id_user_group bigint,
    IN p_starts_at timestamptz,
    IN p_ends_at timestamptz,
    INOUT p_id_access_grant bigint DEFAULT NULL
)
```

- Who: individual: own reservation; company: access.grant
- Returns: p_id_access_grant
- Refused with: grant_within_reservation, grant_source

## revoke_access

Revokes an access grant now.

```sql
PROCEDURE revoke_access(
    IN p_token text,
    IN p_id_access_grant bigint
)
```

- Who: same as grant_access

## issue_access_token

Issues a door access token (20 minutes).

```sql
PROCEDURE issue_access_token(
    IN p_token text,
    INOUT p_access_token text DEFAULT NULL
)
```

- Who: active user
- Returns: p_access_token

## issue_staff_access_token

Issues a staff door access token.

```sql
PROCEDURE issue_staff_access_token(
    IN p_token text,
    INOUT p_access_token text DEFAULT NULL
)
```

- Who: staff with space.enter or space.enter_any
- Returns: p_access_token
- Refused with: staff_permission

## log_entry

Checks the token, the user's right to be in the space and its capacity, and logs an entry or exit.

```sql
PROCEDURE log_entry(
    IN p_access_token text,
    IN p_id_space bigint,
    IN p_direction entry_direction,
    INOUT p_id_entry_log bigint DEFAULT NULL
)
```

- Who: the door (no session, takes the access token)
- Returns: p_id_entry_log
- Refused with: valid_access_token, user_may_enter, staff_may_enter, space_capacity
