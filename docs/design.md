# Why the functions exist

This page explains the ideas behind the routines in this database: what each group is for and why it was built that way. The other pages in this folder say how to call them; the comment above each routine in the SQL files says what that one routine does.

## The overall idea

The database protects its own rules. Tables and constraints hold the data, triggers check the rules that span rows or tables, helper functions hold the logic those checks share, and procedures and read functions are the only way in. The backend can't skip a rule, because it has no rights on the tables at all.

The code is split by job:

- `functions.sql` holds the helpers that triggers and procedures share, so each rule is written once.
- `triggers.sql` holds the rules that must hold however a row is written, even by a superuser fixing data by hand.
- The `procedures_*.sql` files hold what users and staff can do. Each one checks who is calling and what they may do.
- `read_functions.sql` holds everything the backend can read.
- `jobs.sql` holds the work that depends only on time passing, which no trigger can start.
- `grants.sql` locks it all down and checks the locks.

## Calling through procedures only (R12, R14, R15)

Every procedure and read function is `SECURITY DEFINER` and owned by `coworking_owner`, a role nobody can log in as. It runs with the owner's rights, so the backend needs no rights on tables, and a bug in the backend can't write a row the rules wouldn't allow.

Every routine fixes its search path to `pg_catalog, public, pg_temp`. Without that, a caller could make a temporary table with the same name as a real one, and the routine would read the fake one.

The trigger functions are `SECURITY DEFINER` too. Some checks are deferred to commit, which happens after the procedure has returned. Without this, those checks would run with the backend's rights and fail.

`grants.sql` gives the backend EXECUTE on exactly these routines and ends with `grants_check`. That check stops the build if any object isn't owned by the owner, any routine has a different search path, the backend holds a right it shouldn't, or a role has an admin attribute. A mistake in rights is caught when the database is built, not found later in use.

## Sessions and identity

The backend never tells the database who the user is. It passes the session token, and `start_user_session` or `start_staff_session` checks it:

- the token is hashed with `token_hash` and compared with the stored hash, so a stolen copy of the database gives no working tokens;
- the session must be unexpired and unrevoked, and the account must be allowed to act;
- the expiry moves forward, so a session stays open while it is used.

The identity is kept with `set_config(…, true)`, so it lasts one transaction only. A pooled connection can't carry one person's identity into the next request.

One-time codes work the same way. `new_code` makes a 6-digit code and only its hash is stored. `use_code` checks only the newest code of a purpose and counts wrong tries; five lock the code, so it can't be guessed.

## Permissions

Company roles and staff roles can inherit from each other (`company_role_has_permission`, `staff_role_has_permission`), so a manager gets everything an employee has without listing it twice. `trg_no_company_role_cycle` and `trg_no_staff_role_cycle` stop a role from inheriting from itself, which would make every check loop.

Staff permissions can be tied to a building. A building-level code such as `building.manage` works only in the building of the role assignment, and its `_any` pair works everywhere. `staff_has_permission` handles both. `require_staff_permission` and `require_company_permission` turn a missing permission into a named refusal.

The system admin always has every staff permission, including ones added later (`trg_admin_gets_permission`, `trg_admin_keeps_permissions`). `check_system_admin` makes sure someone always holds that role, so nobody can lock everyone out of the system.

## Booking rules in one place

All booking rules live in `booking_problem`: starting in the future, a space that isn't retired, inside opening hours, not on a closed day, not out of order, and no overlap. It returns the first rule a booking breaks instead of raising it, so it can be used in four ways:

- the booking triggers raise it, so no row can ever break the rules;
- procedures call it first, so the refusal names the real reason (an overlap, not "not enough tokens");
- `space_is_free` and `free_spaces` use it to show only spaces that can actually be booked;
- `cancel_broken_singles` uses it after a closure or an opening-hours change, to find exactly the bookings that no longer fit.

With one rule source, these four can never disagree.

## Locks and their order

Two bookings at the same moment could both pass the overlap check, and two payments could both spend the same allowance. So every change to a client takes its locks first, always in the same order, through `lock_client_scope`:

1. the spaces, lowest id first (`lock_spaces`);
2. the client's subscription periods that haven't ended (`lock_client_periods`);
3. the client (`lock_client`).

Taking locks in one fixed order everywhere means two transactions can't wait for each other forever. Overlap between singles is also an exclusion constraint, as a last line of defence.

## Tokens and allowance

A client pays for bookings from two pools: the allowance of their subscription period, and tokens they bought. `split_cost` divides a booking's cost, allowance first. `token_cost` and `trg_single_cost` work out the cost from the space's rate on the day the booking is made, and keep it fixed unless the time changes.

- **Allowance** is held in the period (`allowance_left`). `take_allowance` and `trg_allowance` take it from the period the booking's start falls into, and move it when a booking moves to another period.
- **Bought tokens** are entries in `token_balance_entries`, which only ever grows. `clients.token_balance` is a cached sum kept by `trg_token_balance`, because summing all entries on every booking would be slow and would race.
- **Cancelling** gives everything back through `trg_cancel_return`, except when the client was blocked.

`check_single_tokens` runs at commit, because a booking and its token entries are written in separate statements. It makes sure a confirmed single has spent exactly its bought part and a cancelled one nothing.

## Subscriptions and periods

A subscription runs in fixed periods of 720 hours, counted from its start (`on_period_grid`). The period length is copied onto the subscription when it starts (`trg_subscription_start`), so changing the setting later doesn't move anyone's periods.

A period exists only once it is paid. `trg_payment_result` opens the period with its allowance when the payment is recorded as paid, so allowance is never given for unpaid time. If a period payment fails, it ends the subscription. `bill_due_periods` creates the next payment at the price valid when the period starts, and `fail_stale_payments` fails payments left pending too long.

## Weekly bookings and repeats

A periodic reservation holds a weekly slot, possibly with no end date, so its single bookings can't all be made up front. `create_repeats` makes them up to the repeat lead time (28 days) ahead and pays each one. `create_due_repeats` keeps that window filled. `create_periodic` creates and pays the first repeats at once, so a weekly booking that can't be paid is refused at the start instead of failing later.

When a repeat can't be paid, the weekly booking becomes payment overdue. After the grace period (14 days) `expire_unpaid_repeats` expires its unpaid repeats and ends it (`trg_repeat_expiry`, `trg_expiry_ends_periodic`); paying in time puts it back (`trg_overdue_cleared`). `trg_lead_longer_than_grace` keeps the lead time longer than the grace period, so an unpaid repeat always expires before its start and never blocks the slot unpaid.

## Closures and retirements

When staff close a building for a day or mark a space out of order, `trg_space_unavailable` cancels the bookings it hits. When they retire a place or change opening hours, `cancel_broken_singles` and `end_retired_periodics` do the same. The client always gets a full return, because the cancellation wasn't their fault.

## Blocking

Blocking takes effect at once, so `block_client` locks everything first and `block_client_now` then cancels bookings without a return, ends what is running and logs the client out. A company whose owners are all blocked couldn't be managed any more, so `clients_to_block` blocks it too. `reassign_company_owner` lets staff give it a new owner.

## Dated values

Prices, allowances, token costs and opening hours are rows valid from a date. `trg_dated_values_frozen` never lets a valid row change: a change is a new row from a later date. Old bookings and payments can therefore always be explained by the values of their time. Rows that aren't valid yet can still be corrected or removed (`remove_planned_*`), because nobody has relied on them.

## Checks at commit

Some things can't be true after every single statement. A new company and its owner's membership are two inserts, and so are a client and its user account. Those rules are deferred constraint triggers that run at commit:

- one subtype per client, reservation and request;
- every company has an owner, and there is always a system admin;
- every currency and tier has its prices;
- an invoice has payments on it;
- the tokens of a single add up.

## History

`trg_change_history` writes every insert, update and delete of the important tables, with old and new values and who did it, because staff and companies need to see who changed what. Entry logs, history and token entries only ever grow (`trg_append_only`). Memberships, membership roles and settings are ended or changed, never deleted (`trg_no_delete`).

## Doors

A door calls `log_entry` with a short-lived access token. `entry_problem` checks the token, then whether the person may be in the space (`user_may_be_in`: their own or their company's booking, or an access grant), then the space's capacity. `people_inside` counts only people whose booking or grant still covers now, so someone who forgot to tap out stops counting when their time ends.

## Reads

The backend reads only through read functions, so the database decides what each user and staff member may see, just as it does for changes. Public facts such as places, opening hours, tiers and prices need no login, so a website can show them before anyone signs in. Building reads use the building's local date, because "today" in Warsaw starts before it does in UTC.

The helpers behind the reads (`payments_of`, `request_rows`, `member_rows`, `staff_rows`) filter inside themselves. Routines with a fixed search path can't be inlined into the query that calls them, so filtering afterwards would read every row first.

## Jobs

Some things happen only because time passes: a period ends, a payment goes stale, a repeat comes into the lead time. No trigger fires for that, so `jobs.sql` has one procedure for each. Each job handles a limited batch in one transaction and can be run again safely, so a missed or doubled run does no harm. `run_jobs` runs them all, from pg_cron or from the backend.

## Versions

`schema_versions` and `schema_version()` let a migration script check which version the database is at before it changes anything, so running it twice does nothing.
