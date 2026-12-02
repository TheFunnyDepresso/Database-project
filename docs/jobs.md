# Scheduled jobs

Jobs take no session token. `jobs_schedule.sql` registers them with pg_cron; without pg_cron the backend calls `CALL run_jobs();` every 15 minutes. Each job handles at most `p_limit` rows per run and is safe to run again.

Source: `jobs.sql, jobs_schedule.sql`.

## bill_due_periods

Creates the pending payment for the next period of every running subscription whose current period has ended, at the tier price valid at the period start. The backend then charges the saved payment method and calls record_payment_result.

```sql
PROCEDURE bill_due_periods(
    IN p_limit integer DEFAULT 500,
    INOUT p_count integer DEFAULT NULL
)
```

- Who: pg_cron or backend
- Returns: p_count: payments created

## fail_stale_payments

Marks payments still pending payment_timeout (3 days) after their due date as failed; a failed period payment ends its subscription as unpaid.

```sql
PROCEDURE fail_stale_payments(
    IN p_limit integer DEFAULT 500,
    INOUT p_count integer DEFAULT NULL
)
```

- Who: pg_cron or backend
- Returns: p_count

## expire_unpaid_repeats

Periodic reservations payment-overdue longer than repeat_grace (14 days): their unpaid repeats expire (nothing returned) and they end; paid repeats stay. Also expires unpaid repeats whose start has passed.

```sql
PROCEDURE expire_unpaid_repeats(
    IN p_limit integer DEFAULT 500,
    INOUT p_count integer DEFAULT NULL
)
```

- Who: pg_cron or backend
- Returns: p_count: repeats expired

## create_due_repeats

Creates the repeats of every running periodic reservation up to repeat_lead_time (28 days) ahead, paid from allowance or tokens; one that can't be paid is unpaid and the periodic reservation becomes payment overdue.

```sql
PROCEDURE create_due_repeats(
    IN p_limit integer DEFAULT 500,
    INOUT p_count integer DEFAULT NULL
)
```

- Who: pg_cron or backend
- Returns: p_count: repeats created

## end_finished_periodics

Ends periodic reservations whose end date has passed (local date of the building).

```sql
PROCEDURE end_finished_periodics(
    IN p_limit integer DEFAULT 500,
    INOUT p_count integer DEFAULT NULL
)
```

- Who: pg_cron or backend
- Returns: p_count

## complete_past_reservations

Marks confirmed singles that have ended as completed.

```sql
PROCEDURE complete_past_reservations(
    IN p_limit integer DEFAULT 5000,
    INOUT p_count integer DEFAULT NULL
)
```

- Who: pg_cron or backend
- Returns: p_count

## delete_unverified_accounts

Deletes accounts still unverified unverified_account_cleanup (14 days) after they were created, with their codes and sessions; an account with any other data is kept.

```sql
PROCEDURE delete_unverified_accounts(
    IN p_limit integer DEFAULT 500,
    INOUT p_count integer DEFAULT NULL
)
```

- Who: pg_cron or backend
- Returns: p_count: accounts deleted

## run_jobs

Runs all seven jobs above in order, each with its default batch size.

```sql
PROCEDURE run_jobs(
    INOUT p_summary text DEFAULT NULL
)
```

- Who: pg_cron or backend
- Returns: p_summary: one line of counts
