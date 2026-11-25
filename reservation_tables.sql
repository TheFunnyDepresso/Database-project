BEGIN TRANSACTION;

CREATE TYPE single_reservation_status AS ENUM (
    'confirmed',
    'unpaid',
    'cancelled',
    'completed',
    'expired'
);

CREATE TYPE periodic_reservation_status AS ENUM (
    'active',
    'payment_overdue',
    'ended'
);

CREATE TABLE reservations (
    id_reservation bigint generated always as identity,
    id_client bigint not null,
    id_reservation_request bigint unique,
    id_made_by_membership bigint,
    created_at timestamptz not null default now(),
    PRIMARY KEY (id_reservation),
    CONSTRAINT chk_reservation_one_booking_path CHECK (num_nonnulls(id_reservation_request,
        id_made_by_membership) <= 1)
);

CREATE TABLE single_reservations (
    id_single_reservation bigint generated always as identity,
    id_reservation bigint not null unique,
    id_periodic_reservation bigint,
    id_space bigint not null,
    id_cancelled_by_staff_member bigint,
    id_cancelled_by_user_account bigint,
    starts_at timestamptz not null check (extract(epoch from starts_at) % 3600 = 0),
    ends_at timestamptz not null check (extract(epoch from ends_at) % 3600 = 0),
    token_cost integer not null check (token_cost >= 0),
    allowance_part integer not null check (allowance_part >= 0),
    bought_part integer not null check (bought_part >= 0),
    status single_reservation_status not null default 'confirmed',
    cancelled_at timestamptz,
    cancel_reason varchar(255),
    PRIMARY KEY (id_single_reservation),
    CONSTRAINT uq_single_reservation_repeat UNIQUE (id_periodic_reservation, starts_at),
    CONSTRAINT chk_single_reservation_cancelled_by_one CHECK (num_nonnulls(id_cancelled_by_staff_member,
        id_cancelled_by_user_account) <= 1),
    CONSTRAINT chk_single_reservation_order CHECK (ends_at > starts_at),
    CONSTRAINT chk_single_reservation_token_parts CHECK (allowance_part + bought_part = token_cost),
    CONSTRAINT chk_single_reservation_cancelled CHECK ((status = 'cancelled') = (cancelled_at IS NOT NULL)),
    CONSTRAINT chk_single_reservation_cancel_fields CHECK (status = 'cancelled' OR (cancel_reason IS NULL
        AND id_cancelled_by_staff_member IS NULL AND id_cancelled_by_user_account IS NULL)),
    CONSTRAINT chk_single_reservation_unpaid CHECK (status <> 'unpaid'
        OR id_periodic_reservation IS NOT NULL),
    CONSTRAINT excl_single_reservation_space EXCLUDE USING gist (id_space WITH =,
        tstzrange(starts_at, ends_at) WITH &&) WHERE (status IN ('confirmed', 'unpaid')),
    FOREIGN KEY (id_reservation) REFERENCES reservations(id_reservation) ON DELETE RESTRICT,
    FOREIGN KEY (id_space) REFERENCES spaces(id_space) ON DELETE RESTRICT
);

CREATE TABLE periodic_reservations (
    id_periodic_reservation bigint generated always as identity,
    id_reservation bigint not null unique,
    id_space bigint not null,
    status periodic_reservation_status not null default 'active',
    status_changed_at timestamptz not null default now(),
    start_time time not null check (start_time = date_trunc('hour', start_time)),
    end_time time not null check (end_time = date_trunc('hour', end_time)),
    starts_on date not null,
    ends_on date,
    weekday smallint not null check (weekday BETWEEN 1 AND 7),
    PRIMARY KEY (id_periodic_reservation),
    CONSTRAINT chk_periodic_reservation_order CHECK (end_time > start_time AND ends_on >= starts_on),
    CONSTRAINT chk_periodic_reservation_ended CHECK (status <> 'ended' OR ends_on IS NOT NULL),
    FOREIGN KEY (id_reservation) REFERENCES reservations(id_reservation) ON DELETE RESTRICT,
    FOREIGN KEY (id_space) REFERENCES spaces(id_space) ON DELETE RESTRICT
);

CREATE TABLE reservation_requests (
    id_reservation_request bigint generated always as identity,
    id_request bigint not null unique,
    id_space bigint not null,
    starts_at timestamptz not null check (extract(epoch from starts_at) % 3600 = 0),
    ends_at timestamptz not null check (extract(epoch from ends_at) % 3600 = 0),
    PRIMARY KEY (id_reservation_request),
    CONSTRAINT chk_reservation_request_order CHECK (ends_at > starts_at)
);

COMMIT;

