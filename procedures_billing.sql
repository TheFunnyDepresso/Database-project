BEGIN TRANSACTION;

CREATE PROCEDURE save_payment_method(p_token text, p_id_company bigint, p_provider_reference text, p_card_last4 text,
                                     INOUT p_id_payment_method bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company, 'subscription.manage');
BEGIN
    INSERT INTO payment_methods (id_client, provider_reference, card_last4)
    VALUES (v_client, p_provider_reference, p_card_last4) RETURNING id_payment_method INTO p_id_payment_method;
END $$;

CREATE PROCEDURE buy_tokens(p_token text, p_id_company bigint, p_id_currency character(3), p_token_count integer,
                            INOUT p_id_payment bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company, 'reservation.book_direct');
    v_purchase token_purchases%ROWTYPE;
BEGIN
    INSERT INTO token_purchases (id_client, id_currency, token_count, unit_price, total)
    VALUES (v_client, p_id_currency, p_token_count, 0, 0) RETURNING * INTO v_purchase;
    INSERT INTO payments (amount, id_currency, due_on, id_token_purchase)
    VALUES (v_purchase.total, p_id_currency, current_date, v_purchase.id_token_purchase)
    RETURNING id_payment INTO p_id_payment;
END $$;

CREATE FUNCTION current_subscription(p_id_client bigint) RETURNS bigint
LANGUAGE sql STABLE SET search_path = pg_catalog, public AS $$
    SELECT id_subscription FROM subscriptions
    WHERE id_client = p_id_client AND starts_at <= now() AND (ends_at IS NULL OR ends_at > now());
$$;

CREATE PROCEDURE start_subscription(p_token text, p_id_company bigint, p_id_tier bigint, p_id_currency character(3),
                                    p_id_payment_method bigint, INOUT p_id_payment bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company, 'subscription.manage');
    v_current subscriptions%ROWTYPE;
    v_new subscriptions%ROWTYPE;
    v_price numeric := tier_price(p_id_tier, p_id_currency, current_date);
BEGIN
    PERFORM lock_client(v_client);
    SELECT * INTO v_current FROM subscriptions WHERE id_subscription = current_subscription(v_client) FOR UPDATE;
    IF FOUND AND v_current.ends_at IS NOT NULL AND v_current.end_reason = 'client_cancelled'
       AND (v_current.id_tier, v_current.id_currency) = (p_id_tier, p_id_currency) THEN
        UPDATE subscriptions SET ends_at = NULL, end_reason = NULL, id_payment_method = p_id_payment_method
        WHERE id_subscription = v_current.id_subscription;
        p_id_payment := NULL;
        RETURN;
    END IF;
    IF v_price IS NULL THEN
        PERFORM raise_rule('tier_price', format('tier %s has no price in %s', p_id_tier, p_id_currency));
    END IF;
    IF v_current.id_subscription IS NOT NULL THEN
        UPDATE subscriptions SET ends_at = now(), end_reason = 'tier_change'
        WHERE id_subscription = v_current.id_subscription;
    END IF;
    INSERT INTO subscriptions (id_tier, id_client, id_payment_method, id_currency)
    VALUES (p_id_tier, v_client, p_id_payment_method, p_id_currency) RETURNING * INTO v_new;
    INSERT INTO payments (amount, id_currency, due_on, id_subscription, period_starts_at)
    VALUES (v_price, p_id_currency, current_date, v_new.id_subscription, v_new.starts_at)
    RETURNING id_payment INTO p_id_payment;
END $$;

CREATE PROCEDURE change_tier(p_token text, p_id_company bigint, p_id_tier bigint,
                             INOUT p_id_payment bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company, 'subscription.manage');
    v_current subscriptions%ROWTYPE;
BEGIN
    SELECT * INTO v_current FROM subscriptions WHERE id_subscription = current_subscription(v_client);
    IF NOT FOUND THEN
        PERFORM raise_rule('current_subscription', 'there is no subscription to change');
    END IF;
    CALL start_subscription(p_token, p_id_company, p_id_tier, v_current.id_currency, v_current.id_payment_method,
                            p_id_payment);
END $$;

CREATE PROCEDURE end_subscription(p_token text, p_id_company bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company, 'subscription.manage');
    v_current subscriptions%ROWTYPE;
BEGIN
    SELECT * INTO v_current FROM subscriptions WHERE id_subscription = current_subscription(v_client) FOR UPDATE;
    IF NOT FOUND OR v_current.ends_at IS NOT NULL THEN
        PERFORM raise_rule('current_subscription', 'there is no running subscription to end');
    END IF;
    UPDATE subscriptions
    SET ends_at = greatest(now(), coalesce((SELECT max(starts_at) FROM subscription_periods
                                            WHERE id_subscription = v_current.id_subscription)
                                           + v_current.period_length, now())),
        end_reason = 'client_cancelled'
    WHERE id_subscription = v_current.id_subscription;
END $$;

CREATE PROCEDURE record_payment_result(p_id_payment bigint, p_paid boolean, p_provider_transaction_no text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    v_pay payments%ROWTYPE;
    v_periodic bigint;
    v_client bigint := payment_client(p_id_payment);
BEGIN
    IF v_client IS NULL THEN
        PERFORM raise_rule('payment_exists', format('there is no payment %s', p_id_payment));
    END IF;
    PERFORM lock_client_scope(v_client, ARRAY(SELECT p.id_space FROM periodic_reservations p
        JOIN reservations r ON r.id_reservation = p.id_reservation
        WHERE r.id_client = v_client AND p.status <> 'ended'));
    SELECT * INTO v_pay FROM payments WHERE id_payment = p_id_payment FOR UPDATE;
    IF v_pay.status = 'paid' AND p_paid AND v_pay.provider_transaction_no = p_provider_transaction_no THEN
        RETURN;
    END IF;
    IF v_pay.status <> 'pending' THEN
        PERFORM raise_rule('payment_once', format('payment %s is already %s', p_id_payment, v_pay.status));
    END IF;
    IF p_paid THEN
        UPDATE payments SET status = 'paid', paid_on = current_date, provider_transaction_no = p_provider_transaction_no
        WHERE id_payment = p_id_payment;
        IF v_pay.id_subscription IS NOT NULL THEN
            FOR v_periodic IN
                SELECT p.id_periodic_reservation FROM periodic_reservations p
                JOIN reservations r ON r.id_reservation = p.id_reservation
                WHERE r.id_client = (SELECT id_client FROM subscriptions WHERE id_subscription = v_pay.id_subscription)
                  AND p.status <> 'ended'
                ORDER BY p.id_space, p.id_periodic_reservation
            LOOP
                PERFORM create_repeats(v_periodic, repeats_until(v_periodic));
            END LOOP;
        END IF;
    ELSE
        UPDATE payments SET status = 'failed' WHERE id_payment = p_id_payment;
    END IF;
END $$;

CREATE PROCEDURE issue_invoice(p_token text, p_id_client bigint, p_invoice_number text, p_id_payments bigint[],
                               INOUT p_id_invoice bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    v_staff bigint := start_staff_session(p_token);
BEGIN
    PERFORM require_staff_permission(v_staff, 'invoice.issue');
    INSERT INTO invoices (id_client, invoice_number, billing_data_copy)
    VALUES (p_id_client, p_invoice_number,
            coalesce((SELECT billing_data FROM companies WHERE id_client = p_id_client),
                     (SELECT full_name || ', ' || email FROM user_accounts WHERE id_client = p_id_client)))
    RETURNING id_invoice INTO p_id_invoice;
    INSERT INTO invoice_items (id_invoice, id_payment) SELECT p_id_invoice, unnest(p_id_payments);
END $$;

CREATE PROCEDURE change_payment_method(p_token text, p_id_company bigint, p_id_payment_method bigint)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
    v_client bigint := acting_client(start_user_session(p_token), p_id_company, 'subscription.manage');
BEGIN
    UPDATE subscriptions SET id_payment_method = p_id_payment_method
    WHERE id_subscription = current_subscription(v_client);
    IF NOT FOUND THEN
        PERFORM raise_rule('current_subscription', 'there is no subscription to change');
    END IF;
END $$;

COMMIT;
