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
    name character varying(50) not null unique,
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
    FOREIGN KEY (id_currency) REFERENCES currencies(id_currency) ON DELETE RESTRICT
);

CREATE TABLE invoices(
    id_invoice bigint generated always as identity not null unique,
    id_client bigint not null,
    invoice_number character varying(30) not null unique,
    issued_on date not null,
    billing_data_copy text not null,
    PRIMARY KEY (id_invoice)
);

CREATE TABLE tiers(
    id_tier bigint generated always as identity not null unique,
    name character varying(50) not null unique,
    position integer not null,
    retired_on date,
    PRIMARY KEY (id_tier),
    CONSTRAINT uq_tier_position UNIQUE (position) DEFERRABLE INITIALLY IMMEDIATE
);

CREATE TABLE subscriptions(
    id_subscription bigint generated always as identity not null unique,
    id_tier bigint not null,
    id_client bigint not null,
    id_payment_method bigint not null,
    starts_on date not null,
    ends_on date,
    end_reason subscription_end_reason,
    PRIMARY KEY (id_subscription),
    FOREIGN KEY (id_tier) REFERENCES tiers(id_tier) ON DELETE RESTRICT
);

CREATE TABLE invoice_items(
    id_invoice_item bigint generated always as identity not null unique,
    id_invoice bigint not null,
    id_payment bigint not null unique,
    PRIMARY KEY (id_invoice_item),
    FOREIGN KEY (id_invoice) REFERENCES invoices(id_invoice) ON DELETE RESTRICT
);

CREATE TABLE payment_methods(
    id_payment_method bigint generated always as identity not null unique,
    id_client bigint not null,
    provider_reference character varying(100) not null unique,
    card_last4 character(4),
    PRIMARY KEY (id_payment_method)
);

CREATE TABLE payments(
    id_payment bigint generated always as identity not null unique,
    amount numeric(12,2) not null,
    id_currency character(3) not null,
    id_exchange_rate bigint,
    id_token_purchase bigint,
    id_subscription_month bigint,
    amount_pln numeric(12,2) not null,
    provider_transaction_no character varying(100) unique,
    due_on date not null,
    paid_on date,
    status payment_status not null default 'pending',
    PRIMARY KEY (id_payment),
    -- a payment pays for exactly one thing
    CONSTRAINT chk_payment_one_item CHECK (num_nonnulls(id_token_purchase, id_subscription_month) = 1),
    FOREIGN KEY (id_currency) REFERENCES currencies(id_currency) ON DELETE RESTRICT,
    FOREIGN KEY (id_exchange_rate) REFERENCES exchange_rates(id_exchange_rate) ON DELETE RESTRICT
);

CREATE TABLE subscription_months(
    id_subscription_month bigint generated always as identity not null unique,
    id_subscription bigint not null,
    month date not null,
    allowance_left integer not null,
    price_charged numeric(12,2) not null,
    PRIMARY KEY (id_subscription_month),
    UNIQUE (id_subscription, month),
    FOREIGN KEY (id_subscription) REFERENCES subscriptions(id_subscription) ON DELETE RESTRICT
);

CREATE TABLE refunds(
    id_refund bigint generated always as identity not null unique,
    id_payment bigint not null,
    amount numeric(12,2) not null,
    amount_pln numeric(12,2) not null,
    refunded_on date not null,
    PRIMARY KEY (id_refund),
    FOREIGN KEY (id_payment) REFERENCES payments(id_payment) ON DELETE RESTRICT
);

CREATE TABLE tier_allowances(
    id_tier_allowance bigint generated always as identity not null unique,
    id_tier bigint not null,
    tokens integer not null,
    valid_from date not null,
    PRIMARY KEY (id_tier_allowance),
    UNIQUE (id_tier, valid_from),
    FOREIGN KEY (id_tier) REFERENCES tiers(id_tier) ON DELETE RESTRICT
);

CREATE TABLE tier_prices(
    id_tier_price bigint generated always as identity not null unique,
    id_tier bigint not null,
    price numeric(12,2) not null,
    valid_from date not null,
    PRIMARY KEY (id_tier_price),
    UNIQUE (id_tier, valid_from),
    FOREIGN KEY (id_tier) REFERENCES tiers(id_tier) ON DELETE RESTRICT
);

CREATE TABLE token_purchases(
    id_token_purchase bigint generated always as identity not null unique,
    id_client bigint not null,
    token_count integer not null,
    unit_price numeric(12,2) not null,
    total numeric(12,2) not null,
    purchased_at timestamptz not null default now(),
    PRIMARY KEY (id_token_purchase)
);

CREATE TABLE token_balance_entries(
    id_token_balance_entry bigint generated always as identity not null unique,
    id_token_purchase bigint unique,
    id_refund bigint unique,
    id_single_reservation bigint,
    token_change integer not null,
    recorded_at timestamptz not null default now(),
    PRIMARY KEY (id_token_balance_entry),
    CONSTRAINT chk_token_balance_entry_one_source CHECK (num_nonnulls(id_token_purchase, id_single_reservation, id_refund) = 1),
    FOREIGN KEY (id_token_purchase) REFERENCES token_purchases(id_token_purchase) ON DELETE RESTRICT,
    FOREIGN KEY (id_refund) REFERENCES refunds(id_refund) ON DELETE RESTRICT
);

CREATE TABLE token_prices(
    id_token_price bigint generated always as identity not null unique,
    price numeric(12,2) not null,
    valid_from date not null unique,
    PRIMARY KEY (id_token_price)
);

CREATE UNIQUE INDEX uq_subscription_active ON subscriptions (id_client) WHERE ends_on IS NULL;

COMMIT;