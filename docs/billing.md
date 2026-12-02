# Tokens, subscriptions, payments and invoices

Money comes in only through payments: the database creates a pending payment, the backend charges the payment provider and reports the answer with `record_payment_result`.

Source: `procedures_billing.sql`.

## save_payment_method

Saves a payment method (the provider's reference and the card's last 4 digits).

```sql
PROCEDURE save_payment_method(
    IN p_token text,
    IN p_id_company bigint,
    IN p_provider_reference text,
    IN p_card_last4 text,
    INOUT p_id_payment_method bigint DEFAULT NULL
)
```

- Who: own client, or company: subscription.manage
- Returns: p_id_payment_method

## buy_tokens

Creates a token purchase at today's token price and its pending payment. The tokens reach the balance when the payment is recorded as paid.

```sql
PROCEDURE buy_tokens(
    IN p_token text,
    IN p_id_company bigint,
    IN p_id_currency character,
    IN p_token_count integer,
    INOUT p_id_payment bigint DEFAULT NULL
)
```

- Who: own client, or company: reservation.book_direct
- Returns: p_id_payment: charge it, then call record_payment_result
- Refused with: currency_not_retired, price_snapshot

## start_subscription

Starts a subscription now and creates the pending payment of its first period. Same tier and currency as a cancelled running one undoes the cancellation; another tier ends the old one now (tier_change).

```sql
PROCEDURE start_subscription(
    IN p_token text,
    IN p_id_company bigint,
    IN p_id_tier bigint,
    IN p_id_currency character,
    IN p_id_payment_method bigint,
    INOUT p_id_payment bigint DEFAULT NULL
)
```

- Who: own client, or company: subscription.manage
- Returns: p_id_payment, or NULL when a cancellation was undone
- Refused with: tier_current (retired tier), tier_price, own_payment_method, currency_not_retired

## change_tier

Moves the running subscription to another tier (start_subscription with the current currency and payment method).

```sql
PROCEDURE change_tier(
    IN p_token text,
    IN p_id_company bigint,
    IN p_id_tier bigint,
    INOUT p_id_payment bigint DEFAULT NULL
)
```

- Who: own client, or company: subscription.manage
- Returns: p_id_payment
- Refused with: current_subscription

## end_subscription

Cancels the running subscription at the end of its paid period (client_cancelled).

```sql
PROCEDURE end_subscription(
    IN p_token text,
    IN p_id_company bigint
)
```

- Who: own client, or company: subscription.manage
- Refused with: current_subscription

## change_payment_method

Moves the running subscription to another saved payment method of the same client.

```sql
PROCEDURE change_payment_method(
    IN p_token text,
    IN p_id_company bigint,
    IN p_id_payment_method bigint
)
```

- Who: own client, or company: subscription.manage
- Refused with: current_subscription, own_payment_method

## record_payment_result

Records the payment provider's answer. Paid: a token purchase adds its tokens, a period payment creates the period with its allowance. Failed: a period payment ends the subscription as unpaid. The same paid answer again changes nothing.

```sql
PROCEDURE record_payment_result(
    IN p_id_payment bigint,
    IN p_paid boolean,
    IN p_provider_transaction_no text
)
```

- Who: backend only (no session)
- Refused with: payment_exists, payment_once

## issue_invoice

Issues an invoice for a client's paid payments, copying the billing data; frozen once issued.

```sql
PROCEDURE issue_invoice(
    IN p_token text,
    IN p_id_client bigint,
    IN p_invoice_number text,
    IN p_id_payments bigint[],
    INOUT p_id_invoice bigint DEFAULT NULL
)
```

- Who: staff: invoice.issue
- Returns: p_id_invoice
- Refused with: invoice_payments, invoice_has_items
