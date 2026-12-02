# Backend API of the coworking database

Everything the backend can run lives in the database as procedures (run with `CALL`) and read functions (run with `SELECT`). The backend has no rights on tables: it changes data through procedures and reads it through read functions, and every rule is checked inside the database.

| File | What it covers |
| --- | --- |
| [design.md](design.md) | Why the functions exist: the ideas and reasons behind each group |
| [accounts.md](accounts.md) | Registration, email verification, password reset, log-in and log-out for users and staff |
| [companies.md](companies.md) | Companies, members, roles, groups, requests and their decisions |
| [billing.md](billing.md) | Payment methods, tokens, subscriptions, payment results, invoices |
| [bookings.md](bookings.md) | Single and periodic reservations, access grants, door tokens and entries |
| [admin.md](admin.md) | Staff work: buildings, spaces, layout, hours, prices, tiers, currencies, staff, roles, blocking, settings |
| [reads.md](reads.md) | Read functions: public catalog lists, client reads and staff reads |
| [jobs.md](jobs.md) | Scheduled jobs (pg_cron) |
| [errors.md](errors.md) | Every refusal rule and what it means |
| [permissions.md](permissions.md) | Permission codes and which role holds them |

## How to call

Procedures return their `INOUT` parameters as one result row. Pass `NULL` (or leave out) the `INOUT` parameters:

```sql
CALL log_in('anna', 'secret123', NULL);
-- p_token: 3f9c…  (keep it; every later call takes it as p_token)

CALL book_single('3f9c…', NULL, 12, '2026-12-01 10:00+01', '2026-12-01 12:00+01', NULL);
-- p_id_single_reservation: 481

SELECT * FROM my_reservations('3f9c…');
```

Named arguments work too: `CALL book_single(p_token => $1, p_id_company => NULL, p_id_space => $2, p_starts_at => $3, p_ends_at => $4)`.

## Rules that apply to every call

- Sessions: `log_in` and `staff_log_in` return a token. User sessions last 7 days and staff sessions 8 hours after their last use; every call extends them. An unverified, blocked or ended account can't act.
- Acting for a company: procedures with `p_id_company` act for the user themselves when it is `NULL`, and for that company (with the needed company permission) when it is set.
- Time: pass `timestamptz` values with an offset. Bookings start and end on full hours, lie inside one local day of the building and inside its opening hours. The database runs in UTC; each building has its own IANA time zone.
- Money: amounts have 2 decimals; currencies are 3 capital letters (`PLN`). Bookings are paid in tokens only: the tier allowance of the current period first, then bought tokens. Nothing is bought automatically; a call short of tokens is refused and names the tokens to buy.
- Errors: a refused call raises SQLSTATE `23000` with the message `rule: detail` and changes nothing (see [errors.md](errors.md)).
- Payments: the database creates pending payments (`buy_tokens`, `start_subscription`, `change_tier`, the `bill_due_periods` job). The backend charges the provider and reports back with `record_payment_result`. A payment still pending after 3 days fails.
- Locks: every procedure locks the space, then the client's subscription periods, then the client, so parallel calls never double-book or overspend.
- Access: coworking_backend can run every routine documented here and nothing else (`grants.sql`). `record_payment_result` and the jobs take no session token, so the backend must only call them from trusted code, never on a client's request.

## Typical flows

1. New user: `register_user` → send the code by email → `verify_email` → `log_in`.
2. Tokens: `save_payment_method` → `buy_tokens` → charge the provider → `record_payment_result(id, true, provider_no)`.
3. Subscription: `start_subscription` → charge → `record_payment_result`; later periods are billed by the `bill_due_periods` job.
4. Booking: `find_free_spaces` → `book_single`; change or cancel until 1 hour before the start.
5. Weekly booking: `create_periodic` (pays the next 28 days at once) → the `create_due_repeats` job adds the next weeks; if one can't be paid, `pay_overdue_repeat` within 14 days.
6. Company: `create_company` → `invite_member` (verified users only) → `answer_invitation`; members `request_reservation`, managers `decide_request`.
7. Door: `issue_access_token` → the door calls `log_entry(token, space, 'in')` and `'out'`.

## Settings

Staff change these with `set_setting` (staff permission `settings.manage`). Every value is an interval greater than zero, and `repeat_lead_time` must stay longer than `repeat_grace`.

| Code | Default | Used for |
| --- | --- | --- |
| subscription_period | 720 hours | Length of a subscription period, copied to each new subscription |
| repeat_grace | 14 days | How long unpaid repeats wait after a periodic reservation became overdue |
| repeat_lead_time | 28 days | How far ahead repeats are created and paid |
| access_token_lifetime | 20 minutes | How long a door token works |
| verification_code_lifetime | 24 hours | How long an email verification code works |
| reset_code_lifetime | 30 minutes | How long a password reset code works |
| user_session_lifetime | 7 days | User session after its last use |
| staff_session_lifetime | 8 hours | Staff session after its last use |
| unverified_account_cleanup | 14 days | When an unverified account is deleted |
| booking_change_deadline | 1 hour | How long before the start a client can still change or cancel |
| payment_timeout | 3 days | When a pending payment counts as failed |

Fixed in the code: one-time codes have 6 digits and lock after 5 wrong tries; passwords have at least 8 characters.
