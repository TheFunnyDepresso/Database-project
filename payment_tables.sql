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
    'client_cancelled',
    'tier_retired',
    'currency_retired'
);

CREATE TABLE currencies(
    id_currency character(3) not null check (id_currency ~ '^[A-Z]{3}$'),
    retired_on date,
    PRIMARY KEY (id_currency)
);

CREATE TABLE invoices(
    id_invoice bigint generated always as identity not null unique,
    id_client bigint not null,
    invoice_number character varying(30) not null unique check (btrim(invoice_number) <> ''),
    issued_at timestamptz not null default now(),
    billing_data_copy text not null check (btrim(billing_data_copy) <> ''),
    PRIMARY KEY (id_invoice)
);

CREATE TABLE tiers(
    id_tier bigint generated always as identity not null unique,
    name character varying(50) not null unique check (btrim(name) <> ''),
    position integer not null check (position > 0),
    retired_on date,
    PRIMARY KEY (id_tier),
    CONSTRAINT uq_tier_position UNIQUE (position) DEFERRABLE INITIALLY IMMEDIATE
);

CREATE TABLE subscriptions(
    id_subscription bigint generated always as identity not null unique,
    id_tier bigint not null,
    id_client bigint not null,
    id_payment_method bigint not null,
    id_currency character(3) not null,
    starts_at timestamptz not null default now(),
    ends_at timestamptz,
    period_length interval not null,
    end_reason subscription_end_reason,
    PRIMARY KEY (id_subscription),
    CONSTRAINT chk_subscription_order CHECK (ends_at >= starts_at),
    CONSTRAINT chk_subscription_end_reason CHECK ((ends_at IS NULL) = (end_reason IS NULL)),
    CONSTRAINT excl_subscription_period EXCLUDE USING gist (id_client WITH =,
        tstzrange(starts_at, ends_at) WITH &&),
    FOREIGN KEY (id_currency) REFERENCES currencies(id_currency) ON DELETE RESTRICT,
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
    provider_reference character varying(100) not null unique check (btrim(provider_reference) <> ''),
    card_last4 character(4) check (card_last4 ~ '^[0-9]{4}$'),
    PRIMARY KEY (id_payment_method)
);

CREATE TABLE payments(
    id_payment bigint generated always as identity not null unique,
    amount numeric(12,2) not null check (amount > 0),
    id_currency character(3) not null,
    id_token_purchase bigint,
    id_subscription bigint,
    period_starts_at timestamptz,
    provider_transaction_no character varying(100) unique,
    due_on date not null,
    paid_on date,
    status payment_status not null default 'pending',
    PRIMARY KEY (id_payment),
    CONSTRAINT chk_payment_one_item CHECK (num_nonnulls(id_token_purchase, id_subscription) = 1),
    CONSTRAINT chk_payment_period CHECK ((id_subscription IS NULL) = (period_starts_at IS NULL)),
    CONSTRAINT chk_payment_paid CHECK ((status = 'paid') = (paid_on IS NOT NULL)),
    CONSTRAINT chk_payment_provider_no CHECK (status <> 'paid' OR provider_transaction_no IS NOT NULL),
    FOREIGN KEY (id_currency) REFERENCES currencies(id_currency) ON DELETE RESTRICT,
    FOREIGN KEY (id_subscription) REFERENCES subscriptions(id_subscription) ON DELETE RESTRICT
);

CREATE TABLE subscription_periods(
    id_subscription_period bigint generated always as identity not null unique,
    id_subscription bigint not null,
    id_payment bigint not null unique,
    starts_at timestamptz not null,
    allowance_left integer not null check (allowance_left >= 0),
    price_charged numeric(12,2) not null check (price_charged >= 0),
    PRIMARY KEY (id_subscription_period),
    UNIQUE (id_subscription, starts_at),
    FOREIGN KEY (id_subscription) REFERENCES subscriptions(id_subscription) ON DELETE RESTRICT,
    FOREIGN KEY (id_payment) REFERENCES payments(id_payment) ON DELETE RESTRICT
);

CREATE TABLE tier_allowances(
    id_tier_allowance bigint generated always as identity not null unique,
    id_tier bigint not null,
    tokens integer not null check (tokens >= 0),
    valid_from date not null,
    PRIMARY KEY (id_tier_allowance),
    UNIQUE (id_tier, valid_from),
    FOREIGN KEY (id_tier) REFERENCES tiers(id_tier) ON DELETE RESTRICT
);

CREATE TABLE tier_prices(
    id_tier_price bigint generated always as identity not null unique,
    id_tier bigint not null,
    id_currency character(3) not null,
    price numeric(12,2) not null check (price >= 0),
    valid_from date not null,
    PRIMARY KEY (id_tier_price),
    UNIQUE (id_tier, id_currency, valid_from),
    FOREIGN KEY (id_tier) REFERENCES tiers(id_tier) ON DELETE RESTRICT,
    FOREIGN KEY (id_currency) REFERENCES currencies(id_currency) ON DELETE RESTRICT
);

CREATE TABLE token_purchases(
    id_token_purchase bigint generated always as identity not null unique,
    id_client bigint not null,
    id_currency character(3) not null,
    token_count integer not null check (token_count > 0),
    unit_price numeric(12,2) not null check (unit_price >= 0),
    total numeric(12,2) not null check (total >= 0),
    purchased_at timestamptz not null default now(),
    PRIMARY KEY (id_token_purchase),
    CONSTRAINT chk_token_purchase_total CHECK (total = token_count * unit_price),
    FOREIGN KEY (id_currency) REFERENCES currencies(id_currency) ON DELETE RESTRICT
);

CREATE TABLE token_balance_entries(
    id_token_balance_entry bigint generated always as identity not null unique,
    id_token_purchase bigint unique,
    id_single_reservation bigint,
    token_change integer not null check (token_change <> 0),
    recorded_at timestamptz not null default now(),
    PRIMARY KEY (id_token_balance_entry),
    CONSTRAINT chk_token_balance_entry_one_source CHECK (num_nonnulls(id_token_purchase,
        id_single_reservation) = 1),
    FOREIGN KEY (id_token_purchase) REFERENCES token_purchases(id_token_purchase) ON DELETE RESTRICT
);

CREATE TABLE token_prices(
    id_token_price bigint generated always as identity not null unique,
    id_currency character(3) not null,
    price numeric(12,2) not null check (price >= 0),
    valid_from date not null,
    PRIMARY KEY (id_token_price),
    UNIQUE (id_currency, valid_from),
    FOREIGN KEY (id_currency) REFERENCES currencies(id_currency) ON DELETE RESTRICT
);

CREATE UNIQUE INDEX uq_payment_pending_token_purchase ON payments (id_token_purchase)
    WHERE status = 'pending';
CREATE UNIQUE INDEX uq_payment_pending_period ON payments (id_subscription,
    period_starts_at) WHERE status = 'pending';
CREATE UNIQUE INDEX uq_payment_paid_token_purchase ON payments (id_token_purchase) WHERE status = 'paid';
CREATE UNIQUE INDEX uq_payment_paid_period ON payments (id_subscription,
    period_starts_at) WHERE status = 'paid';

COMMIT;