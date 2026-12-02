BEGIN TRANSACTION;

-- Job: creates the pending payment for the next period of every running subscription whose period has
-- ended.
CREATE PROCEDURE bill_due_periods(p_limit integer DEFAULT 500, INOUT p_count integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v record;
BEGIN
    p_count := 0;
    FOR v IN
        SELECT s.id_subscription, s.id_client, s.id_tier, s.id_currency,
            l.last_start + s.period_length AS next_start
        FROM subscriptions s
        CROSS JOIN LATERAL (SELECT max(p.starts_at) AS last_start FROM subscription_periods p
                            WHERE p.id_subscription = s.id_subscription) l
        WHERE l.last_start IS NOT NULL AND l.last_start + s.period_length <= now()
          AND (s.ends_at IS NULL OR s.ends_at > l.last_start + s.period_length)
          AND NOT EXISTS (SELECT 1 FROM payments y WHERE y.id_subscription = s.id_subscription
                          AND y.period_starts_at = l.last_start + s.period_length)
        ORDER BY s.id_client, s.id_subscription
        LIMIT p_limit
    LOOP
        PERFORM lock_client(v.id_client);
        INSERT INTO payments (amount, id_currency, due_on, id_subscription, period_starts_at)
        VALUES (tier_price(v.id_tier, v.id_currency, v.next_start::date), v.id_currency, current_date,
                v.id_subscription, v.next_start);
        p_count := p_count + 1;
    END LOOP;
END $$;

-- Job: marks payments still pending too long after their due date as failed.
CREATE PROCEDURE fail_stale_payments(p_limit integer DEFAULT 500, INOUT p_count integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v record;
BEGIN
    p_count := 0;
    FOR v IN
        SELECT id_payment, payment_client(id_payment) AS id_client FROM payments
        WHERE status = 'pending' AND due_on + setting('payment_timeout') <= now()
        ORDER BY payment_client(id_payment), id_payment
        LIMIT p_limit
    LOOP
        PERFORM lock_client_scope(v.id_client, '{}');
        UPDATE payments SET status = 'failed' WHERE id_payment = v.id_payment AND status = 'pending';
        p_count := p_count + 1;
    END LOOP;
END $$;

-- Job: expires the unpaid repeats of weekly bookings overdue for longer than the grace period, and ends
-- those bookings.
CREATE PROCEDURE expire_unpaid_repeats(p_limit integer DEFAULT 500, INOUT p_count integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v record;
    v_n integer;
BEGIN
    p_count := 0;
    FOR v IN
        SELECT p.id_periodic_reservation, p.id_space, r.id_client FROM periodic_reservations p
        JOIN reservations r ON r.id_reservation = p.id_reservation
        WHERE p.status = 'payment_overdue' AND p.status_changed_at <= now() - setting('repeat_grace')
        ORDER BY r.id_client, p.id_periodic_reservation
        LIMIT p_limit
    LOOP
        PERFORM lock_client_scope(v.id_client, ARRAY[v.id_space]);
        PERFORM 1 FROM periodic_reservations
            WHERE id_periodic_reservation = v.id_periodic_reservation FOR UPDATE;
        UPDATE single_reservations SET status = 'expired'
        WHERE id_periodic_reservation = v.id_periodic_reservation AND status = 'unpaid';
        GET DIAGNOSTICS v_n = ROW_COUNT;
        UPDATE periodic_reservations p SET status = 'ended',
               ends_on = greatest(p.starts_on, (now() AT TIME ZONE space_time_zone(p.id_space))::date)
        WHERE p.id_periodic_reservation = v.id_periodic_reservation AND p.status = 'payment_overdue';
        p_count := p_count + v_n;
    END LOOP;
    UPDATE single_reservations SET status = 'expired'
    WHERE id_single_reservation IN (SELECT id_single_reservation FROM single_reservations
                                    WHERE status = 'unpaid' AND starts_at <= now() LIMIT p_limit);
    GET DIAGNOSTICS v_n = ROW_COUNT;
    p_count := p_count + v_n;
END $$;

-- Job: creates the repeats of every running weekly booking up to the lead time ahead.
CREATE PROCEDURE create_due_repeats(p_limit integer DEFAULT 500, INOUT p_count integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v record;
BEGIN
    p_count := 0;
    FOR v IN
        SELECT p.id_periodic_reservation FROM periodic_reservations p
        JOIN reservations r ON r.id_reservation = p.id_reservation
        LEFT JOIN LATERAL (SELECT max(s.starts_at) AS last_start FROM single_reservations s
                           WHERE s.id_periodic_reservation = p.id_periodic_reservation) l ON true
        WHERE p.status <> 'ended'
          AND coalesce(l.last_start,
              p.starts_on::timestamptz) < now() + setting('repeat_lead_time') - interval '7 days'
          AND (p.ends_on IS NULL OR coalesce(l.last_start::date, p.starts_on) < p.ends_on)
        ORDER BY r.id_client, p.id_periodic_reservation
        LIMIT p_limit
    LOOP
        p_count := p_count + create_repeats(v.id_periodic_reservation,
            repeats_until(v.id_periodic_reservation));
    END LOOP;
END $$;

-- Job: ends weekly bookings whose end date has passed.
CREATE PROCEDURE end_finished_periodics(p_limit integer DEFAULT 500, INOUT p_count integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v record;
BEGIN
    p_count := 0;
    FOR v IN
        SELECT p.id_periodic_reservation, p.id_space, r.id_client FROM periodic_reservations p
        JOIN reservations r ON r.id_reservation = p.id_reservation
        WHERE p.status <> 'ended' AND p.ends_on < (now() AT TIME ZONE space_time_zone(p.id_space))::date
        ORDER BY r.id_client, p.id_periodic_reservation
        LIMIT p_limit
    LOOP
        PERFORM lock_client_scope(v.id_client, ARRAY[v.id_space]);
        UPDATE periodic_reservations SET status = 'ended'
        WHERE id_periodic_reservation = v.id_periodic_reservation AND status <> 'ended';
        p_count := p_count + 1;
    END LOOP;
END $$;

-- Job: marks confirmed singles that are over as completed.
CREATE PROCEDURE complete_past_reservations(p_limit integer DEFAULT 5000, INOUT p_count integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    UPDATE single_reservations SET status = 'completed'
    WHERE id_single_reservation IN (SELECT id_single_reservation FROM single_reservations
                                    WHERE status = 'confirmed' AND ends_at <= now()
                                    ORDER BY ends_at LIMIT p_limit);
    GET DIAGNOSTICS p_count = ROW_COUNT;
END $$;

-- Job: deletes accounts that were never verified, with their codes and sessions.
CREATE PROCEDURE delete_unverified_accounts(p_limit integer DEFAULT 500, INOUT p_count integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v record;
BEGIN
    p_count := 0;
    FOR v IN
        SELECT id_user_account, id_client FROM user_accounts
        WHERE status = 'unverified' AND created_at <= now() - setting('unverified_account_cleanup')
        ORDER BY id_user_account
        LIMIT p_limit
    LOOP
        BEGIN
            DELETE FROM one_time_codes WHERE id_user_account = v.id_user_account;
            DELETE FROM user_sessions WHERE id_user_account = v.id_user_account;
            DELETE FROM user_accounts WHERE id_user_account = v.id_user_account;
            DELETE FROM clients WHERE id_client = v.id_client;
            p_count := p_count + 1;
        EXCEPTION WHEN foreign_key_violation THEN
            NULL;
        END;
    END LOOP;
END $$;

-- Runs all the jobs once, in order, and returns how many rows each one handled.
CREATE PROCEDURE run_jobs(INOUT p_summary text DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    v_billed integer;
    v_failed integer;
    v_expired integer;
    v_created integer;
    v_ended integer;
    v_completed integer;
    v_deleted integer;
BEGIN
    CALL bill_due_periods(500, v_billed);
    CALL fail_stale_payments(500, v_failed);
    CALL expire_unpaid_repeats(500, v_expired);
    CALL create_due_repeats(500, v_created);
    CALL end_finished_periodics(500, v_ended);
    CALL complete_past_reservations(5000, v_completed);
    CALL delete_unverified_accounts(500, v_deleted);
    p_summary := format('billed %s, failed %s, expired %s, repeats %s, ended %s, completed %s, deleted %s',
                        v_billed, v_failed, v_expired, v_created, v_ended, v_completed, v_deleted);
END $$;

COMMIT;