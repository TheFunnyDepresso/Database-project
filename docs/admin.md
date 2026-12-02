# Staff administration

Staff procedures take the staff session token. A building-level code works only in the buildings of the staff member's roles; its `_any` pair works everywhere. Dates for prices and opening hours are today or later; a value already valid never changes.

Source: `procedures_admin.sql`.

## add_building

Adds a building with its IANA time zone (a whole number of hours from UTC).

```sql
PROCEDURE add_building(
    IN p_token text,
    IN p_name text,
    IN p_address text,
    IN p_time_zone text,
    IN p_description text,
    INOUT p_id_building bigint DEFAULT NULL
)
```

- Who: staff: building.create
- Returns: p_id_building
- Refused with: whole_hour_time_zone

## change_building

Changes name, address, description and (optionally) the time zone.

```sql
PROCEDURE change_building(
    IN p_token text,
    IN p_id_building bigint,
    IN p_name text,
    IN p_address text,
    IN p_description text,
    IN p_time_zone text DEFAULT NULL
)
```

- Who: staff: building.manage
- Refused with: time_zone_frozen (bookings exist)

## add_floor

Adds a floor.

```sql
PROCEDURE add_floor(
    IN p_token text,
    IN p_id_building bigint,
    IN p_floor_number integer,
    INOUT p_id_floor bigint DEFAULT NULL
)
```

- Who: staff: building.manage
- Returns: p_id_floor

## change_floor

Changes a floor number.

```sql
PROCEDURE change_floor(
    IN p_token text,
    IN p_id_floor bigint,
    IN p_floor_number integer
)
```

- Who: staff: building.manage

## add_room

Adds a room on a floor.

```sql
PROCEDURE add_room(
    IN p_token text,
    IN p_id_floor bigint,
    IN p_room_number text,
    INOUT p_id_room bigint DEFAULT NULL
)
```

- Who: staff: space.manage
- Returns: p_id_room

## change_room

Changes a room number.

```sql
PROCEDURE change_room(
    IN p_token text,
    IN p_id_room bigint,
    IN p_room_number text
)
```

- Who: staff: space.manage

## add_space

Adds a space with its first token cost per minute (valid today).

```sql
PROCEDURE add_space(
    IN p_token text,
    IN p_id_room bigint,
    IN p_id_space_type bigint,
    IN p_name text,
    IN p_capacity integer,
    IN p_tokens_per_minute integer,
    INOUT p_id_space bigint DEFAULT NULL
)
```

- Who: staff: space.manage
- Returns: p_id_space
- Refused with: space_type_current

## change_space

Changes a space's name, capacity and description.

```sql
PROCEDURE change_space(
    IN p_token text,
    IN p_id_space bigint,
    IN p_name text,
    IN p_capacity integer,
    IN p_description text
)
```

- Who: staff: space.manage

## set_layout

Sets the centre of a floor, room or space, and the outline file (URL) of a floor or room.

```sql
PROCEDURE set_layout(
    IN p_token text,
    IN p_kind text,
    IN p_id bigint,
    IN p_center_x numeric,
    IN p_center_y numeric,
    IN p_outline_url text DEFAULT NULL
)
```

- Who: staff: layout.manage
- Refused with: place_kind, place_exists, outline_place

## add_space_type

Adds a space type.

```sql
PROCEDURE add_space_type(
    IN p_token text,
    IN p_name text,
    IN p_description text,
    INOUT p_id_space_type bigint DEFAULT NULL
)
```

- Who: staff: space_type.manage
- Returns: p_id_space_type

## change_space_type

Changes a space type's name and description.

```sql
PROCEDURE change_space_type(
    IN p_token text,
    IN p_id_space_type bigint,
    IN p_name text,
    IN p_description text
)
```

- Who: staff: space_type.manage

## retire_space_type

Retires a space type from a date (today or later); no new spaces of that type.

```sql
PROCEDURE retire_space_type(
    IN p_token text,
    IN p_id_space_type bigint,
    IN p_on date
)
```

- Who: staff: space_type.manage
- Refused with: change_from_today

## retire_place

Retires a building, floor, room or space from a date; cancels the singles from that date with a full return and ends the periodic reservations that reach it.

```sql
PROCEDURE retire_place(
    IN p_token text,
    IN p_kind text,
    IN p_id bigint,
    IN p_on date
)
```

- Who: staff: building.manage (building, floor) or space.manage (room, space)
- Refused with: change_from_today, place_kind, place_exists

## set_opening_hours

Sets the opening hours of one weekday from a date (today or later), or corrects planned hours with that date. Cancels singles outside the new hours (full return) and ends periodic reservations that no longer fit.

```sql
PROCEDURE set_opening_hours(
    IN p_token text,
    IN p_id_building bigint,
    IN p_weekday integer,
    IN p_opens_at time,
    IN p_closes_at time,
    IN p_valid_from date
)
```

- Who: staff: building.manage
- Refused with: change_from_today, dated_values_frozen

## remove_planned_opening_hours

Removes opening hours that are not valid yet.

```sql
PROCEDURE remove_planned_opening_hours(
    IN p_token text,
    IN p_id_building bigint,
    IN p_weekday integer,
    IN p_valid_from date
)
```

- Who: staff: building.manage
- Refused with: planned_only, dated_values_frozen

## add_closed_day

Closes a building on a day (today or later); its singles that day are cancelled with a full return.

```sql
PROCEDURE add_closed_day(
    IN p_token text,
    IN p_id_building bigint,
    IN p_closed_on date,
    IN p_reason text
)
```

- Who: staff: building.manage
- Refused with: change_from_today

## remove_closed_day

Removes a closed day that is still ahead.

```sql
PROCEDURE remove_closed_day(
    IN p_token text,
    IN p_id_building bigint,
    IN p_closed_on date
)
```

- Who: staff: building.manage
- Refused with: planned_only

## mark_out_of_order

Marks a space out of order (no end = until further notice); overlapping singles are cancelled with a full return.

```sql
PROCEDURE mark_out_of_order(
    IN p_token text,
    IN p_id_space bigint,
    IN p_starts_at timestamptz,
    IN p_ends_at timestamptz,
    IN p_reason text,
    INOUT p_id_out_of_order_period bigint DEFAULT NULL
)
```

- Who: staff: space.out_of_order
- Returns: p_id_out_of_order_period

## end_out_of_order

Ends an out-of-order period now or at a given time after its start.

```sql
PROCEDURE end_out_of_order(
    IN p_token text,
    IN p_id_out_of_order_period bigint,
    IN p_ends_at timestamptz DEFAULT NULL
)
```

- Who: staff: space.out_of_order
- Refused with: out_of_order_open

## set_space_token_cost

Sets a space's token cost per minute from a date (today or later), or corrects a planned one. Existing bookings keep their cost.

```sql
PROCEDURE set_space_token_cost(
    IN p_token text,
    IN p_id_space bigint,
    IN p_tokens_per_minute integer,
    IN p_valid_from date
)
```

- Who: staff: space.price
- Refused with: change_from_today, dated_values_frozen

## remove_planned_space_token_cost

Removes a space token cost that is not valid yet.

```sql
PROCEDURE remove_planned_space_token_cost(
    IN p_token text,
    IN p_id_space bigint,
    IN p_valid_from date
)
```

- Who: staff: space.price
- Refused with: planned_only, dated_values_frozen

## set_tier_price

Sets a tier's price in a currency from a date, or corrects a planned one.

```sql
PROCEDURE set_tier_price(
    IN p_token text,
    IN p_id_tier bigint,
    IN p_id_currency character,
    IN p_price numeric,
    IN p_valid_from date
)
```

- Who: staff: price.manage
- Refused with: change_from_today, dated_values_frozen

## remove_planned_tier_price

Removes a planned tier price.

```sql
PROCEDURE remove_planned_tier_price(
    IN p_token text,
    IN p_id_tier bigint,
    IN p_id_currency character,
    IN p_valid_from date
)
```

- Who: staff: price.manage
- Refused with: planned_only, dated_values_frozen

## set_token_price

Sets the token price in a currency from a date, or corrects a planned one.

```sql
PROCEDURE set_token_price(
    IN p_token text,
    IN p_id_currency character,
    IN p_price numeric,
    IN p_valid_from date
)
```

- Who: staff: price.manage
- Refused with: change_from_today, dated_values_frozen

## remove_planned_token_price

Removes a planned token price.

```sql
PROCEDURE remove_planned_token_price(
    IN p_token text,
    IN p_id_currency character,
    IN p_valid_from date
)
```

- Who: staff: price.manage
- Refused with: planned_only, dated_values_frozen

## add_tier

Adds a tier at a position (later tiers move down) with its allowance and prices, e.g. p_prices = '{"PLN": 300}'.

```sql
PROCEDURE add_tier(
    IN p_token text,
    IN p_name text,
    IN p_position integer,
    IN p_tokens integer,
    IN p_prices jsonb,
    INOUT p_id_tier bigint DEFAULT NULL
)
```

- Who: staff: tier.manage
- Returns: p_id_tier
- Refused with: tier_has_prices

## change_tier_details

Renames a tier and moves it to another position.

```sql
PROCEDURE change_tier_details(
    IN p_token text,
    IN p_id_tier bigint,
    IN p_name text,
    IN p_position integer
)
```

- Who: staff: tier.manage
- Refused with: tier_position

## set_tier_allowance

Sets a tier's token allowance per period from a date, or corrects a planned one.

```sql
PROCEDURE set_tier_allowance(
    IN p_token text,
    IN p_id_tier bigint,
    IN p_tokens integer,
    IN p_valid_from date
)
```

- Who: staff: tier.manage
- Refused with: change_from_today, dated_values_frozen

## remove_planned_tier_allowance

Removes a planned tier allowance.

```sql
PROCEDURE remove_planned_tier_allowance(
    IN p_token text,
    IN p_id_tier bigint,
    IN p_valid_from date
)
```

- Who: staff: tier.manage
- Refused with: planned_only, dated_values_frozen

## retire_tier

Retires a tier from a date: no new subscriptions; running ones keep being billed.

```sql
PROCEDURE retire_tier(
    IN p_token text,
    IN p_id_tier bigint,
    IN p_on date
)
```

- Who: staff: tier.manage
- Refused with: change_from_today

## add_currency

Adds a currency with its token price and a price for every tier, e.g. p_tier_prices = '{"1": 25, "2": 50}' (tier id: price).

```sql
PROCEDURE add_currency(
    IN p_token text,
    IN p_id_currency character,
    IN p_token_price numeric,
    IN p_tier_prices jsonb
)
```

- Who: staff: currency.manage
- Refused with: currency_has_prices

## retire_currency

Retires a currency from a date; running subscriptions in it keep being billed at their last price.

```sql
PROCEDURE retire_currency(
    IN p_token text,
    IN p_id_currency character,
    IN p_on date
)
```

- Who: staff: currency.manage
- Refused with: change_from_today

## end_grandfathered_subscriptions

Ends every running subscription on a retired tier or currency at the end of its paid period (tier_retired, currency_retired). Pass one of the two.

```sql
PROCEDURE end_grandfathered_subscriptions(
    IN p_token text,
    IN p_id_tier bigint,
    IN p_id_currency character,
    INOUT p_ended integer DEFAULT NULL
)
```

- Who: staff: tier.manage (tier) or currency.manage (currency)
- Returns: p_ended: how many were ended
- Refused with: grandfathered_kind

## add_staff_member

Adds a staff member with a bcrypt password hash.

```sql
PROCEDURE add_staff_member(
    IN p_token text,
    IN p_name text,
    IN p_email text,
    IN p_contact_data text,
    IN p_bank_account_number bytea,
    IN p_password text,
    IN p_employed_from date,
    INOUT p_id_staff_member bigint DEFAULT NULL
)
```

- Who: staff: staff.manage
- Returns: p_id_staff_member
- Refused with: password_length

## change_staff_member

Changes a staff member's name, email, contact data, bank account and payroll info.

```sql
PROCEDURE change_staff_member(
    IN p_token text,
    IN p_id_staff_member bigint,
    IN p_name text,
    IN p_email text,
    IN p_contact_data text,
    IN p_bank_account_number bytea,
    IN p_payroll_info text
)
```

- Who: staff: staff.manage

## assign_staff_role

Gives a staff member a role, in one building or with no building (then only the role's _any codes apply), from now or a later time.

```sql
PROCEDURE assign_staff_role(
    IN p_token text,
    IN p_id_staff_member bigint,
    IN p_id_staff_role bigint,
    IN p_id_building bigint,
    IN p_starts_at timestamptz DEFAULT NULL,
    INOUT p_id_staff_role_assignment bigint DEFAULT NULL
)
```

- Who: staff: staff.manage
- Returns: p_id_staff_role_assignment

## end_staff_role

Ends a role assignment now or later.

```sql
PROCEDURE end_staff_role(
    IN p_token text,
    IN p_id_staff_role_assignment bigint,
    IN p_ends_at timestamptz DEFAULT NULL
)
```

- Who: staff: staff.manage
- Refused with: role_open, one_system_admin

## end_employment

Sets the last day of employment (today or later) and ends the role assignments after it.

```sql
PROCEDURE end_employment(
    IN p_token text,
    IN p_id_staff_member bigint,
    IN p_employed_until date
)
```

- Who: staff: staff.manage
- Refused with: change_from_today, one_system_admin

## add_staff_payment

Records a payment to a staff member, copying their bank account.

```sql
PROCEDURE add_staff_payment(
    IN p_token text,
    IN p_id_staff_member bigint,
    IN p_amount numeric,
    IN p_id_currency character,
    IN p_paid_on date,
    INOUT p_id_staff_payment bigint DEFAULT NULL
)
```

- Who: staff: staff.pay
- Returns: p_id_staff_payment

## add_staff_role

Adds a staff role, optionally inheriting another.

```sql
PROCEDURE add_staff_role(
    IN p_token text,
    IN p_name text,
    IN p_id_inherits_from_staff_role bigint,
    INOUT p_id_staff_role bigint DEFAULT NULL
)
```

- Who: staff: staff_role.manage
- Returns: p_id_staff_role
- Refused with: no_role_cycle

## change_staff_role

Renames a staff role and changes what it inherits (system admin keeps its name).

```sql
PROCEDURE change_staff_role(
    IN p_token text,
    IN p_id_staff_role bigint,
    IN p_name text,
    IN p_id_inherits_from_staff_role bigint
)
```

- Who: staff: staff_role.manage
- Refused with: role_name_kept, no_role_cycle

## set_staff_role_permission

Gives (true) or takes (false) a staff permission code from a role. System admin always keeps every permission.

```sql
PROCEDURE set_staff_role_permission(
    IN p_token text,
    IN p_id_staff_role bigint,
    IN p_code text,
    IN p_granted boolean
)
```

- Who: staff: staff_role.manage
- Refused with: permission_exists, admin_has_every_permission

## add_company_role

Adds a company role, optionally inheriting another.

```sql
PROCEDURE add_company_role(
    IN p_token text,
    IN p_name text,
    IN p_id_inherits_from_company_role bigint,
    INOUT p_id_company_role bigint DEFAULT NULL
)
```

- Who: staff: company_role.manage
- Returns: p_id_company_role
- Refused with: no_role_cycle

## change_company_role

Renames a company role and changes what it inherits (owner and employee keep their names).

```sql
PROCEDURE change_company_role(
    IN p_token text,
    IN p_id_company_role bigint,
    IN p_name text,
    IN p_id_inherits_from_company_role bigint
)
```

- Who: staff: company_role.manage
- Refused with: role_name_kept, no_role_cycle

## set_company_role_permission

Gives or takes a company permission code from a company role.

```sql
PROCEDURE set_company_role_permission(
    IN p_token text,
    IN p_id_company_role bigint,
    IN p_code text,
    IN p_granted boolean
)
```

- Who: staff: company_role.manage
- Refused with: permission_exists

## block_client

Blocks a user or company at once: unfinished singles are cancelled with no return, periodic reservations and the running subscription end, pending payments fail, the user's sessions and access tokens end, and every company left with no active owner is blocked too.

```sql
PROCEDURE block_client(
    IN p_token text,
    IN p_id_client bigint,
    IN p_cause text
)
```

- Who: staff: client.block
- Refused with: client_blockable

## unblock_client

Unblocks a user or company; nothing cancelled comes back.

```sql
PROCEDURE unblock_client(
    IN p_token text,
    IN p_id_client bigint,
    IN p_cause text
)
```

- Who: staff: client.block
- Refused with: client_blocked

## reassign_company_owner

Gives a company the new owner when every owner is blocked; the old owners become employees.

```sql
PROCEDURE reassign_company_owner(
    IN p_token text,
    IN p_id_company bigint,
    IN p_id_new_owner_membership bigint
)
```

- Who: staff: company_owner.reassign
- Refused with: owners_blocked, current_member

## set_setting

Changes a setting's value (an interval greater than zero; repeat_lead_time must stay longer than repeat_grace).

```sql
PROCEDURE set_setting(
    IN p_token text,
    IN p_code text,
    IN p_value interval
)
```

- Who: staff: settings.manage
- Refused with: setting_exists, lead_longer_than_grace
