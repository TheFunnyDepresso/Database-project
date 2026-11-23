BEGIN TRANSACTION;

CREATE TYPE single_reservation_status AS ENUM (
    'confirmed',
    'unpaid',
    'cancelled',
    'completed',
    'no_show'
);

CREATE TYPE periodic_reservation_status AS ENUM (
    'active',
    'payment_overdue',
    'ended'
);

CREATE TABLE reservations (
    id_reservation bigint generated always as identity,
    id_client bigint not null,
    id_space bigint not null,
    id_reservation_request bigint unique,
    id_made_by_membership bigint,
    created_at timestamptz not null default now(),
    PRIMARY KEY (id_reservation),
    CONSTRAINT chk_reservation_one_booking_path CHECK (num_nonnulls(id_reservation_request, id_made_by_membership) <= 1)
);

CREATE TABLE single_reservations (
    id_single_reservation bigint generated always as identity,
    id_reservation bigint not null unique,
    id_periodic_reservation bigint,
    id_cancelled_by_staff_member bigint,
    id_cancelled_by_user_account bigint,
    starts_at timestamptz not null,
    ends_at timestamptz not null,
    token_cost integer not null,
    allowance_part integer not null,
    bought_part integer not null,
    status single_reservation_status not null default 'confirmed',
    cancelled_at timestamptz,
    cancel_reason varchar(255),
    PRIMARY KEY (id_single_reservation),
    CONSTRAINT uq_single_reservation_repeat UNIQUE (id_periodic_reservation, starts_at),
    CONSTRAINT chk_single_reservation_cancelled_by_one CHECK (num_nonnulls(id_cancelled_by_staff_member, id_cancelled_by_user_account) <= 1),
    FOREIGN KEY (id_reservation) REFERENCES reservations(id_reservation) ON DELETE RESTRICT
);

CREATE TABLE periodic_reservations (
    id_periodic_reservation bigint generated always as identity,
    id_reservation bigint not null unique,
    id_payment_method bigint,
    status periodic_reservation_status not null default 'active',
    start_time time not null,
    end_time time not null,
    starts_on date not null,
    ends_on date,
    weekday smallint not null,
    PRIMARY KEY (id_periodic_reservation),
    FOREIGN KEY (id_reservation) REFERENCES reservations(id_reservation) ON DELETE RESTRICT,
    FOREIGN KEY (id_payment_method) REFERENCES payment_methods(id_payment_method) ON DELETE RESTRICT
);

CREATE TABLE reservation_requests (
    id_reservation_request bigint generated always as identity,
    id_request bigint not null unique,
    id_space bigint not null,
    starts_at timestamptz not null,
    ends_at timestamptz not null,
    PRIMARY KEY (id_reservation_request),
    CONSTRAINT uq_reservation_request_space UNIQUE (id_reservation_request, id_space)
);

COMMIT;


