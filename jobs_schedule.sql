DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_available_extensions WHERE name = 'pg_cron') THEN
        RAISE NOTICE 'pg_cron is not installed on this server, so no jobs were scheduled';
        RETURN;
    END IF;
    CREATE EXTENSION IF NOT EXISTS pg_cron;
    PERFORM cron.schedule('bill_due_periods', '*/15 * * * *', 'CALL bill_due_periods()');
    PERFORM cron.schedule('fail_stale_payments', '0 * * * *', 'CALL fail_stale_payments()');
    PERFORM cron.schedule('expire_unpaid_repeats', '*/15 * * * *', 'CALL expire_unpaid_repeats()');
    PERFORM cron.schedule('create_due_repeats', '*/15 * * * *', 'CALL create_due_repeats()');
    PERFORM cron.schedule('end_finished_periodics', '5 0 * * *', 'CALL end_finished_periodics()');
    PERFORM cron.schedule('complete_past_reservations', '*/15 * * * *', 'CALL complete_past_reservations()');
    PERFORM cron.schedule('delete_unverified_accounts', '30 3 * * *', 'CALL delete_unverified_accounts()');
END $$;
