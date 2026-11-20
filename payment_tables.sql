BEGIN TRANSACTION;

CREATE TABLE invoices(
    id_invoice bigint generated always as identity not null unique,
    id_client bigint,
    invoice_number character varying(30),
    issued_on date,
    billing_data text,
    PRIMARY KEY (id_invoice)
);

CREATE TABLE subscriptions(
    id_subscription bigint generated always as identity not null unique,
    id_client bigint,
    id_tier bigint,
    starts_on date,
    ends_on date,
    end_reason character varying(30),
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
    name character varying(30),
    position integer,
    retired_on date,
    PRIMARY KEY (id_tier)
);

CREATE TABLE payment_methods(
    id_payment_method bigint generated always as identity not null unique,
    id_client bigint,
    PRIMARY KEY (id_payment_method)
);

CREATE TABLE payments(
    id_payment bigint generated always as identity not null unique,
    amount numeric,
    currency character(3),
    due_on date,
    paid_on date,
    status character varying(10),
    PRIMARY KEY (id_payment)
);

CREATE TABLE subscription_months(
    id_subscription_month bigint generated always as identity not null unique,
    id_subscription bigint,
    id_payment bigint,
    month date,
    allowance_left integer,
    price_charged numeric,
    currency character(3),
    PRIMARY KEY (id_subscription_month),
    FOREIGN KEY (id_subscription) REFERENCES subscriptions(id_subscription),
    FOREIGN KEY (id_payment) REFERENCES payments(id_payment)
);

CREATE TABLE refunds(
    id_refund bigint generated always as identity not null unique,
    id_payment bigint,
    amount numeric,
    currency character(3),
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
    price numeric,
    currency character(3),
    valid_from date,
    PRIMARY KEY (id_tier_price),
    FOREIGN KEY (id_tier) REFERENCES tiers(id_tier)
);

CREATE TABLE token_purchases(
    id_token_purchase bigint generated always as identity not null unique,
    id_client bigint,
    id_payment bigint,
    token_count integer,
    unit_price numeric,
    currency character(3),
    total numeric,
    purchased_at timestamp without time zone,
    PRIMARY KEY (id_token_purchase),
    FOREIGN KEY (id_payment) REFERENCES payments(id_payment)
);

CREATE TABLE token_balance_entries(
    id_token_balance_entry bigint generated always as identity not null unique,
    id_client bigint,
    id_token_purchase bigint,
    id_refund bigint,
    token_change integer,
    reason character varying(30),
    recorded_at timestamp without time zone,
    PRIMARY KEY (id_token_balance_entry),
    FOREIGN KEY (id_token_purchase) REFERENCES token_purchases(id_token_purchase),
    FOREIGN KEY (id_refund) REFERENCES refunds(id_refund)
);

CREATE TABLE token_prices(
    id_token_price bigint generated always as identity not null unique,
    price numeric,
    currency character(3),
    valid_from date,
    PRIMARY KEY (id_token_price)
);

COMMIT;