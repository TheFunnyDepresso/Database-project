BEGIN TRANSACTION;

CREATE TYPE payment_status AS ENUM (
    'pending',
    'paid',
    'failed'
);

CREATE TYPE subscription_end_reason AS ENUM (
    'tier_change',
    'client_blocked',
    'unpaid',
    'client_cancelled'
);

CREATE TABLE currencies(
    id_currency character(3) not null,
    name character varying(50) not null,
    retired_on date,
    PRIMARY KEY (id_currency)
);

-- PLN has no rate
CREATE TABLE exchange_rates(
    id_exchange_rate bigint generated always as identity not null unique,
    id_currency character(3) not null,
    rate_to_pln numeric(18,6) not null CHECK (rate_to_pln > 0),
    valid_from timestamptz not null,
    PRIMARY KEY (id_exchange_rate),
    UNIQUE (id_currency, valid_from),
    FOREIGN KEY (id_currency) REFERENCES currencies(id_currency)
);

CREATE TABLE invoices(
    id_invoice bigint generated always as identity not null unique,
    invoice_number character varying(30),
    issued_on date,
    billing_data_copy text,
    PRIMARY KEY (id_invoice)
);

CREATE TABLE subscriptions(
    id_subscription bigint generated always as identity not null unique,
    id_tier bigint,
    starts_on date,
    ends_on date,
    end_reason subscription_end_reason,
    PRIMARY KEY (id_subscription)
);

CREATE TABLE invoice_items(
    id_invoice_item bigint generated always as identity not null unique,
    id_invoice bigint,
    PRIMARY KEY (id_invoice_item),
    FOREIGN KEY (id_invoice) REFERENCES invoices(id_invoice)
);

CREATE TABLE tiers(
    id_tier bigint generated always as identity not null unique,
    name character varying(50),
    position integer,
    retired_on date,
    PRIMARY KEY (id_tier)
);

CREATE TABLE payment_methods(
    id_payment_method bigint generated always as identity not null unique,
    provider_reference character varying(100),
    card_last4 character(4),
    PRIMARY KEY (id_payment_method)
);

CREATE TABLE payments(
    id_payment bigint generated always as identity not null unique,
    amount numeric(12,2),
    id_currency character(3),
    id_exchange_rate bigint,
    amount_pln numeric(12,2),
    provider_transaction_no character varying(100) unique,
    due_on date,
    paid_on date,
    status payment_status,
    PRIMARY KEY (id_payment),
    FOREIGN KEY (id_currency) REFERENCES currencies(id_currency),
    FOREIGN KEY (id_exchange_rate) REFERENCES exchange_rates(id_exchange_rate)
);

CREATE TABLE subscription_months(
    id_subscription_month bigint generated always as identity not null unique,
    id_subscription bigint,
    month date,
    allowance_left integer,
    price_charged numeric(12,2),
    PRIMARY KEY (id_subscription_month),
    FOREIGN KEY (id_subscription) REFERENCES subscriptions(id_subscription)
);

CREATE TABLE refunds(
    id_refund bigint generated always as identity not null unique,
    id_payment bigint,
    amount numeric(12,2),
    amount_pln numeric(12,2),
    refunded_on date,
    PRIMARY KEY (id_refund),
    FOREIGN KEY (id_payment) REFERENCES payments(id_payment)
);

CREATE TABLE tier_allowances(
    id_tier_allowance bigint generated always as identity not null unique,
    id_tier bigint,
    tokens integer,
    valid_from date,
    PRIMARY KEY (id_tier_allowance),
    FOREIGN KEY (id_tier) REFERENCES tiers(id_tier)
);

CREATE TABLE tier_prices(
    id_tier_price bigint generated always as identity not null unique,
    id_tier bigint,
    price numeric(12,2),
    valid_from date,
    PRIMARY KEY (id_tier_price),
    FOREIGN KEY (id_tier) REFERENCES tiers(id_tier)
);

CREATE TABLE token_purchases(
    id_token_purchase bigint generated always as identity not null unique,
    token_count integer,
    unit_price numeric(12,2),
    total numeric(12,2),
    purchased_at timestamptz,
    PRIMARY KEY (id_token_purchase)
);

CREATE TABLE token_balance_entries(
    id_token_balance_entry bigint generated always as identity not null unique,
    id_token_purchase bigint,
    id_refund bigint,
    token_change integer,
    recorded_at timestamptz,
    PRIMARY KEY (id_token_balance_entry),
    FOREIGN KEY (id_token_purchase) REFERENCES token_purchases(id_token_purchase),
    FOREIGN KEY (id_refund) REFERENCES refunds(id_refund)
);

CREATE TABLE token_prices(
    id_token_price bigint generated always as identity not null unique,
    price numeric(12,2),
    valid_from date,
    PRIMARY KEY (id_token_price)
);

COMMIT;